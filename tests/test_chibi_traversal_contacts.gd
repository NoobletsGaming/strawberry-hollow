extends "res://tests/sandboxed_test.gd"
## Live New Chibi producers in the Rooftop Gym. Hand alignment is measured here
## for checkpoint 5; target placement and timing are not inferred from IK error.

const GYM := preload("res://levels/rooftop_gym/rooftop_parkour_gym.tscn")
const HANDS: Array[StringName] = [
	ShSupportTarget.SLOT_LEFT_HAND, ShSupportTarget.SLOT_RIGHT_HAND
]
## Expected Chibi contact intervals, independent of controller settings.
const KONG_RELEASE := 0.30
const SPEED_RELEASE := 0.28
const MANTLE_RELEASE := 0.32
const MANTLE_PLANT := 0.10
const MANTLE_DURATION := 0.48

var _gym: Node3D
var _actor: ShCharacter3D
var _traversal: ShTraversalController
var _receiver: ShPoseReceiver
var _modifier: ShPoseModifier3D
var _failures := 0
var _route_support: Node3D
var _pose_stats: Dictionary = {}
var _started_frames: Dictionary = {}
var _expected_frames: Dictionary = {}
var _release_stats: Dictionary = {}
var _last_started_kind := ShTraversalOffer.Kind.NONE
var _production_timing := false
var _production_kind := ShTraversalOffer.Kind.NONE
var _production_stats: Dictionary = {}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var defaults := ShTraversalController.new()
	_check(is_equal_approx(defaults.kong_hand_release_progress, 0.66)
		and is_equal_approx(defaults.speed_hand_release_progress, 0.68)
		and is_equal_approx(defaults.mantle_hand_release_progress, 0.80)
		and is_zero_approx(defaults.mantle_hand_plant_progress),
		"Generic traversal retains its default hand release timings")
	defaults.free()
	_gym = GYM.instantiate() as Node3D
	root.add_child(_gym)
	await _step(5)
	var player := _gym.get_node_or_null("Player") as ChibiPlayer
	if not _check(player != null, "New Chibi Gym player exists"):
		quit(1)
		return
	player.set_controls_enabled(false)
	_actor = player.chibi
	_traversal = _actor.get_node_or_null("TraversalController") as ShTraversalController
	var presenter := _actor.get_node_or_null("AnimationPresenter") as ChibiAnimationPresenter
	if not _check(_traversal != null and presenter != null, "Live traversal and presenter exist"):
		quit(1)
		return
	_receiver = presenter.pose_receiver
	_modifier = presenter.pose_modifier
	if not _check(_receiver != null and _modifier != null, "Live receiver and modifier exist"):
		quit(1)
		return
	# The strict fixture samples the modifier once per physics tick. Preserve
	# the scene's normal settings for the separate production timing pass.
	var skeleton := _modifier.get_skeleton()
	var callback_mode := skeleton.modifier_callback_mode_process
	var interpolated := _modifier.use_physics_interpolation
	skeleton.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_PHYSICS
	_modifier.use_physics_interpolation = false
	_modifier.modification_processed.connect(_on_pose_processed)
	_traversal.traversal_started.connect(_on_traversal_started)
	await _bar_route("VaultBar_Low", ShTraversalOffer.Kind.VAULT_KONG)
	await _bar_route("VaultBar_Med", ShTraversalOffer.Kind.VAULT_SPEED)
	await _bar_route("VaultBar_High", ShTraversalOffer.Kind.MANTLE)
	await _ledge_route()
	await _wall_route()
	skeleton.modifier_callback_mode_process = callback_mode
	_modifier.use_physics_interpolation = interpolated
	_production_timing = true
	await _production_bar_route("VaultBar_Low", ShTraversalOffer.Kind.VAULT_KONG)
	await _production_bar_route("VaultBar_Med", ShTraversalOffer.Kind.VAULT_SPEED)
	await _production_bar_route("VaultBar_High", ShTraversalOffer.Kind.MANTLE)
	print("Traversal producer checks: %d failures" % _failures)
	quit(1 if _failures else 0)


func _bar_route(bar_name: String, kind: ShTraversalOffer.Kind) -> void:
	var bar := _gym.get_node_or_null("Zone1_FlowAndSlides/" + bar_name) as Node3D
	if not _check(bar != null, bar_name + " exists"):
		return
	_route_support = bar
	_pose_stats.clear()
	_expected_frames.clear()
	_release_stats.clear()
	await _drive_bar(bar, kind, true)
	_finish_stats(bar_name, kind)
	_check(_receiver.slot_target(HANDS[0]) == null and _receiver.slot_target(HANDS[1]) == null,
		bar_name + " releases hand targets")


func _drive_bar(bar: Node3D, kind: ShTraversalOffer.Kind, collect_expected: bool) -> void:
	_actor.clear_intent()
	_actor.reset_to(Transform3D(Basis.IDENTITY, Vector3(bar.global_position.x, 0.0, bar.global_position.z + 1.15)))
	await _step(6)
	for frame in 65:
		_actor.set_intent(Vector3.FORWARD, frame >= 4 and frame <= 8, false)
		await physics_frame
		if collect_expected and _traversal.get_active_kind() == kind:
			_sample(kind, bar)
	_actor.clear_intent()
	await _step(10)


## Exercise the same bars with the scene's original modifier timing. Loaded
## callbacks must be accurate, but idle callbacks need not map to physics ticks.
func _production_bar_route(bar_name: String, kind: ShTraversalOffer.Kind) -> void:
	var bar := _gym.get_node_or_null("Zone1_FlowAndSlides/" + bar_name) as Node3D
	if not _check(bar != null, bar_name + " exists for production timing"):
		return
	_route_support = bar
	_production_kind = kind
	_production_stats.clear()
	# At low render rates a short hold can fall between idle poses. Shift the
	# next route by one physics tick to cover the other render phases. Keep all
	# observations from every attempt, including failures.
	for attempt in 3:
		if attempt > 0:
			await _step(1)
		await _drive_bar(bar, kind, false)
		if _production_has_coverage(kind):
			break
	for hand in HANDS:
		if kind == ShTraversalOffer.Kind.VAULT_SPEED and hand == ShSupportTarget.SLOT_LEFT_HAND:
			continue
		var stats: Dictionary = _production_stats.get(hand, {})
		_check(not stats.is_empty() and stats.loaded > 0 and stats.invalid == 0 and stats.over == 0,
			"%s production timing: %s loaded palm accuracy (%s)" % [bar_name, hand, stats])
		print("%s / %s production timing | %s" % [bar_name, hand, stats])
	_route_support = null


func _production_has_coverage(kind: ShTraversalOffer.Kind) -> bool:
	for hand in HANDS:
		if kind == ShTraversalOffer.Kind.VAULT_SPEED and hand == ShSupportTarget.SLOT_LEFT_HAND:
			continue
		var stats: Dictionary = _production_stats.get(hand, {})
		if stats.is_empty() or stats.loaded == 0:
			return false
	return true


func _record_production_pose() -> void:
	# The scene's modifier runs on idle. A physics callback here precedes the
	# interpolated pose and does not represent a rendered hand contact.
	if Engine.is_in_physics_frame():
		return
	if _traversal.get_active_kind() != _production_kind:
		return
	var offer := _traversal.get("_active_offer") as ShTraversalOffer
	if offer == null or offer.get_support_node() != _route_support:
		return
	var progress := _traversal.get_traversal_progress()
	if progress >= _release_progress(_production_kind) or _before_plant(_production_kind, offer, progress):
		return
	var frame := Engine.get_physics_frames()
	# Idle poses interpolate the preceding physics step and the current one.
	var pose_time := float(frame - 1) + Engine.get_physics_interpolation_fraction()
	var settled := pose_time >= _settled_frame(_production_kind, offer, frame)
	for hand in HANDS:
		if _production_kind == ShTraversalOffer.Kind.VAULT_SPEED and hand == ShSupportTarget.SLOT_LEFT_HAND:
			continue
		if not _production_stats.has(hand):
			_production_stats[hand] = {"loaded": 0, "invalid": 0, "over": 0, "worst_cm": 0.0,
				"idle": 0, "acquisition_loaded": 0, "acquisition_over": 0,
				"acquisition_worst_cm": 0.0}
		var stats: Dictionary = _production_stats[hand]
		if settled:
			stats.idle += 1
		var target := _receiver.slot_target(hand)
		if target == null or not _receiver.is_slot_loaded(hand) or _receiver.slot_weight(hand) < 0.999 \
				or _receiver.is_slot_transferring(hand):
			if settled:
				stats.invalid += 1
			continue
		var expected := _expected_palm(offer, hand)
		var sample := _modifier.measure_slot_contact_world(hand)
		if target.source != ShSupportTarget.Source.TRAVERSAL or target.get_support() != _route_support \
				or target.resolve_world_transform(false).origin.distance_to(expected) > 0.001 \
				or not sample.get("valid", false):
			stats.invalid += 1
			continue
		var error_cm := (sample["position"] as Vector3).distance_to(expected) * 100.0
		if settled:
			stats.loaded += 1
			stats.worst_cm = maxf(stats.worst_cm, error_cm)
			if error_cm > 3.0:
				stats.over += 1
		else:
			stats.acquisition_loaded += 1
			stats.acquisition_worst_cm = maxf(stats.acquisition_worst_cm, error_cm)
			if error_cm > 3.0:
				stats.acquisition_over += 1


func _ledge_route() -> void:
	var ledge := _gym.get_node_or_null("Zone2_WallRunAndLedges/LedgeFlat_180") as Node3D
	if not _check(ledge != null, "LedgeFlat_180 exists"):
		return
	_route_support = ledge
	_pose_stats.clear()
	_expected_frames.clear()
	_release_stats.clear()
	_actor.clear_intent()
	_actor.reset_to(Transform3D(Basis.IDENTITY, Vector3(ledge.global_position.x + 2.25, 0.0, ledge.global_position.z)))
	await _step(6)
	for frame in 60:
		_actor.set_intent(Vector3.LEFT, frame >= 3 and frame <= 10, false)
		await physics_frame
		if _traversal.get_active_kind() == ShTraversalOffer.Kind.LEDGE_HANG:
			_sample(ShTraversalOffer.Kind.LEDGE_HANG, ledge)
			break
	for _frame in 12:
		await physics_frame
		if _traversal.get_active_kind() == ShTraversalOffer.Kind.LEDGE_HANG:
			_sample(ShTraversalOffer.Kind.LEDGE_HANG, ledge)
	for frame in 60:
		_actor.set_intent(Vector3.LEFT, frame >= 1 and frame <= 4, false)
		await physics_frame
		if _traversal.get_active_kind() == ShTraversalOffer.Kind.LEDGE_HANG:
			_sample(ShTraversalOffer.Kind.LEDGE_HANG, ledge)
		if _traversal.get_active_kind() == ShTraversalOffer.Kind.MANTLE:
			_sample(ShTraversalOffer.Kind.MANTLE, ledge)
	_actor.clear_intent()
	await _step(10)
	_finish_stats("LedgeFlat_180 hang", ShTraversalOffer.Kind.LEDGE_HANG)
	_finish_stats("LedgeFlat_180 climb", ShTraversalOffer.Kind.MANTLE)


func _wall_route() -> void:
	_actor.clear_intent()
	_actor.reset_to(Transform3D(Basis.IDENTITY, Vector3(-18.75, 0.0, 2.5)))
	await _step(6)
	var wall_frames := 0
	var traversal_hand_frames := 0
	for _frame in 130:
		_actor.set_intent(Vector3(-0.18, 0.0, -1.0).normalized(),
			_actor.global_position.z < 0.35 and _actor.is_on_floor(), false)
		await physics_frame
		if _traversal.get_state_key() == ShTraversalController.WALL_RUNNING_KEY:
			wall_frames += 1
			for hand in HANDS:
				var target := _receiver.slot_target(hand)
				if target != null and target.source == ShSupportTarget.Source.TRAVERSAL:
					traversal_hand_frames += 1
	_actor.clear_intent()
	await _step(8)
	_check(wall_frames > 0, "Wall run entered on actual Gym route")
	_check(traversal_hand_frames == 0, "Wall run has no traversal hand producer")
	print("Wall run | %d frames | no traversal hand target (unsupported grip)" % wall_frames)


func _sample(kind: ShTraversalOffer.Kind, support: Node3D) -> void:
	var offer := _traversal.get("_active_offer") as ShTraversalOffer
	if not _check(offer != null and offer.get_support_node() == support, "Offer uses actual route support"):
		return
	var progress := _traversal.get_traversal_progress()
	var release := _release_progress(kind)
	for hand in HANDS:
		var target := _receiver.slot_target(hand)
		var free_hand := kind == ShTraversalOffer.Kind.VAULT_SPEED and hand == ShSupportTarget.SLOT_LEFT_HAND
		if free_hand or (kind != ShTraversalOffer.Kind.LEDGE_HANG and progress >= release) \
				or _before_plant(kind, offer, progress):
			_check(target == null, "Traversal leaves the hand unclaimed outside the contact interval")
			continue
		_check(target != null and target.source == ShSupportTarget.Source.TRAVERSAL
			and target.get_support() == support, "Expected traversal hand target on route support")
		# physics_frame is emitted before the next physics step. The state
		# observed here belongs to the step that just finished.
		var frame := Engine.get_physics_frames() - 1
		if frame >= _settled_frame(kind, offer, frame):
			var key := "%d/%s" % [kind, hand]
			if not _expected_frames.has(key):
				_expected_frames[key] = {}
			_expected_frames[key][frame] = true


func _release_progress(kind: ShTraversalOffer.Kind) -> float:
	if kind == ShTraversalOffer.Kind.VAULT_KONG:
		return KONG_RELEASE
	if kind == ShTraversalOffer.Kind.VAULT_SPEED:
		return SPEED_RELEASE
	return MANTLE_RELEASE


func _before_plant(kind: ShTraversalOffer.Kind, offer: ShTraversalOffer, progress: float) -> bool:
	return kind == ShTraversalOffer.Kind.MANTLE and offer.kind == ShTraversalOffer.Kind.MANTLE and progress < MANTLE_PLANT


func _settled_frame(kind: ShTraversalOffer.Kind, offer: ShTraversalOffer, frame: int) -> int:
	var start: int = _started_frames.get(kind, frame)
	if kind == ShTraversalOffer.Kind.MANTLE and offer.kind == ShTraversalOffer.Kind.MANTLE:
		start += int(ceil(MANTLE_PLANT * MANTLE_DURATION * Engine.physics_ticks_per_second))
	return start + int(ceil(_modifier.rig_profile.acquire_blend_seconds * Engine.physics_ticks_per_second))


func _finish_stats(label: String, kind: ShTraversalOffer.Kind) -> void:
	var loaded_hands := 0
	for hand in HANDS:
		var key := "%d/%s" % [kind, hand]
		var trace: Dictionary = _pose_stats.get(key, {})
		if not _check(not trace.is_empty(), label + " has post-modifier trace for " + hand):
			continue
		if kind == ShTraversalOffer.Kind.VAULT_SPEED and hand == ShSupportTarget.SLOT_LEFT_HAND:
			_check(trace.unexpected == 0, label + " leaves the left hand free")
			continue
		loaded_hands += 1
		var expected_frames: Dictionary = _expected_frames.get(key, {})
		var sampled_frames: Dictionary = trace.sampled_frames
		var absent_frames: Array = []
		for frame in expected_frames:
			if not sampled_frames.has(frame):
				absent_frames.append(frame)
		_check(expected_frames.size() > 0 and absent_frames.is_empty(),
			"%s has a post-modifier sample for every expected physics frame for %s; missing %s; rejections %s" %
			[label, hand, absent_frames, trace.rejections])
		print("%s / %s | independent expected ticks %d, recorded %d" %
			[label, hand, expected_frames.size(), sampled_frames.size()])
		print("%s / %s | expected %d, observed %d, missing %d, >3cm %d, worst %.2f cm at %d, first %.2f cm at %d, last %.2f cm at %d, blended %d" %
			[label, hand, trace.expected, trace.held, trace.missing, trace.over, trace.worst_cm,
				trace.worst_frame, trace.first_cm, trace.first_frame, trace.last_cm, trace.last_frame, trace.blended])
		print("%s / %s | reach impossible %d, worst excess %.2f cm, unknown %d, transfers %d" %
			[label, hand, trace.unreachable, trace.worst_excess_cm, trace.reach_unknown, trace.transfers])
		_check(trace.expected >= 3 and trace.held == trace.expected and trace.missing == 0,
			"%s covers every expected held frame for %s; rejections %s" % [label, hand, trace.rejections])
		_check(trace.over == 0, label + " remains within 3 cm for " + hand)
	_check(loaded_hands == (1 if kind == ShTraversalOffer.Kind.VAULT_SPEED else 2),
		label + " has the expected number of post-modifier loaded hands")
	if kind != ShTraversalOffer.Kind.LEDGE_HANG:
		for hand in HANDS:
			if kind == ShTraversalOffer.Kind.VAULT_SPEED and hand == ShSupportTarget.SLOT_LEFT_HAND:
				continue
			var key := "%d/%s" % [kind, hand]
			var release: Dictionary = _release_stats.get(key, {})
			_check(not release.is_empty() and release.frames > 0 and release.rises == 0,
				label + " fades the released hand monotonically for " + hand)
			_check(_receiver.slot_effective_target(hand) == null,
				label + " clears the released hand after blending")
			if not release.is_empty():
				print("%s / %s | release blend %d frames, weight %.3f to %.3f" %
					[label, hand, release.frames, release.first, release.last])


func _on_traversal_started(kind: ShTraversalOffer.Kind, offer: ShTraversalOffer) -> void:
	_last_started_kind = kind
	var frame := Engine.get_physics_frames()
	# Climbing from a hang retains its already acquired hands.
	if kind == ShTraversalOffer.Kind.MANTLE and offer.kind == ShTraversalOffer.Kind.LEDGE_HANG:
		frame -= int(ceil(_modifier.rig_profile.acquire_blend_seconds * Engine.physics_ticks_per_second)) + 2
	_started_frames[kind] = frame


## Reconstruct the intended contact from the probe's surface geometry, independently
## of the submitted target and receiver state. These routes use static supports.
func _expected_palm(offer: ShTraversalOffer, hand: StringName) -> Vector3:
	var up := offer.top_normal_world.normalized()
	var forward := (offer.travel_direction - up * offer.travel_direction.dot(up)).normalized()
	if forward.length_squared() < 0.0001:
		forward = offer.travel_direction.normalized()
	var right := forward.cross(up).normalized()
	if right.length_squared() < 0.0001:
		right = Vector3.RIGHT
	var center := offer.top_point_world + forward * 0.08
	var span := 0.16
	if offer.kind == ShTraversalOffer.Kind.LEDGE_HANG:
		center = Vector3(offer.front_hit_world.x, offer.top_point_world.y, offer.front_hit_world.z) + forward * 0.035
		span = 0.17
	return center + right * (span if hand == ShSupportTarget.SLOT_RIGHT_HAND else -span)


## The modifier emits this after its ordered pose pass and post-write measurement.
## Read the active target in the same callback. Acquisition and release are
## reported separately from fully held contacts.
func _on_pose_processed() -> void:
	if not is_instance_valid(_route_support) or _traversal == null:
		return
	if _production_timing:
		_record_production_pose()
		return
	_record_release_blends()
	var kind := _traversal.get_active_kind()
	if kind == ShTraversalOffer.Kind.NONE or kind == ShTraversalOffer.Kind.WALL_RUN:
		return
	var offer := _traversal.get("_active_offer") as ShTraversalOffer
	if offer == null or offer.get_support_node() != _route_support:
		return
	var frame := Engine.get_physics_frames()
	var progress := _traversal.get_traversal_progress()
	var release := _release_progress(kind)
	var settled_frame := _settled_frame(kind, offer, frame)
	for hand in HANDS:
		var key := "%d/%s" % [kind, hand]
		if not _pose_stats.has(key):
			_pose_stats[key] = {"expected": 0, "held": 0, "blended": 0, "over": 0, "first_cm": 0.0,
				"last_cm": 0.0, "worst_cm": 0.0, "worst_frame": -1, "first_frame": -1,
				"last_frame": -1, "sample_frame": -1, "unreachable": 0, "worst_excess_cm": 0.0,
				"reach_unknown": 0, "transfers": 0, "missing": 0, "unexpected": 0,
				"sampled_frames": {}, "rejections": {}}
		var trace: Dictionary = _pose_stats[key]
		if trace.sample_frame == frame:
			continue
		trace.sample_frame = frame
		var target := _receiver.slot_target(hand)

		# The Gym speed vault approaches from its right-hand plant side.
		var free_hand := kind == ShTraversalOffer.Kind.VAULT_SPEED and hand == ShSupportTarget.SLOT_LEFT_HAND
		var released := kind != ShTraversalOffer.Kind.LEDGE_HANG and progress >= release
		if free_hand or released or _before_plant(kind, offer, progress):
			if target != null and target.source == ShSupportTarget.Source.TRAVERSAL:
				trace.unexpected += 1
			continue
		if frame < settled_frame:
			trace.blended += 1
			continue
		trace.expected += 1
		var rejection := ""
		if target == null:
			rejection = "missing target"
		elif target.source != ShSupportTarget.Source.TRAVERSAL or target.get_support() != _route_support:
			rejection = "wrong target source or support"
		elif _receiver.is_slot_transferring(hand):
			rejection = "transferring"
		elif not _receiver.is_slot_loaded(hand) or _receiver.slot_weight(hand) < 0.999:
			rejection = "acquiring (weight %.3f)" % _receiver.slot_weight(hand)
		if not rejection.is_empty():
			trace.missing += 1
			trace.rejections[frame] = rejection
			continue
		var expected := _expected_palm(offer, hand)
		if target.resolve_world_transform(false).origin.distance_to(expected) > 0.001:
			trace.missing += 1
			trace.rejections[frame] = "target differs from expected palm"
			continue
		var sample := _modifier.measure_slot_contact_world(hand)
		if not sample.get("valid", false):
			trace.missing += 1
			trace.rejections[frame] = "invalid palm measurement"
			continue
		var error_cm := (sample["position"] as Vector3).distance_to(expected) * 100.0
		if trace.held == 0:
			trace.first_cm = error_cm
			trace.first_frame = frame
		trace.held += 1
		trace.sampled_frames[frame] = true
		trace.last_cm = error_cm
		trace.last_frame = frame
		if error_cm > 3.0:
			trace.over += 1
		var excess_cm := _reach_excess_cm(hand, expected)
		if is_nan(excess_cm):
			trace.reach_unknown += 1
		elif excess_cm > 0.01:
			trace.unreachable += 1
			trace.worst_excess_cm = maxf(trace.worst_excess_cm, excess_cm)
		if error_cm > trace.worst_cm:
			trace.worst_cm = error_cm
			trace.worst_frame = frame


func _record_release_blends() -> void:
	for hand in HANDS:
		var target := _receiver.slot_effective_target(hand)
		if target == null or target.source != ShSupportTarget.Source.TRAVERSAL \
				or target.get_support() != _route_support or _receiver.slot_target(hand) != null:
			continue
		var key := "%d/%s" % [_last_started_kind, hand]
		var frame := Engine.get_physics_frames()
		var weight := _receiver.slot_weight(hand)
		if not _release_stats.has(key):
			_release_stats[key] = {"frames": 0, "first": weight, "last": weight, "rises": 0, "frame": -1}
		var release: Dictionary = _release_stats[key]
		if release.frame == frame:
			continue
		if weight > float(release.last) + 0.001:
			release.rises += 1
		release.frames += 1
		release.last = weight
		release.frame = frame



## Upper bound on palm reach from the final upper-arm origin. The current
## origin includes any protraction the solver actually applied. Adding the
## full palm offset length allows any wrist orientation, making the bound
## conservative. Nonuniform or missing transforms remain unclassified.
func _reach_excess_cm(hand: StringName, target_world: Vector3) -> float:
	var skeleton := _modifier.get_skeleton()
	var rig := _modifier.rig_profile
	if skeleton == null or rig == null:
		return NAN
	var chain := rig.left_arm_bones if hand == ShSupportTarget.SLOT_LEFT_HAND else rig.right_arm_bones
	if chain.size() < 3:
		return NAN
	var indices: Array[int] = []
	for bone in chain:
		indices.append(skeleton.find_bone(String(bone)))
	if indices[0] < 0 or indices[1] < 0 or indices[2] < 0:
		return NAN
	var world := skeleton.global_transform
	var world_scale := _uniform_scale(world.basis)
	var upper := skeleton.get_bone_global_pose(indices[0])
	var lower := skeleton.get_bone_global_pose(indices[1])
	var tip := skeleton.get_bone_global_pose(indices[2])
	var tip_scale := _uniform_scale(tip.basis)
	if is_nan(world_scale) or is_nan(tip_scale) or absf(world.basis.determinant()) < 0.000001:
		return NAN
	var first_length := upper.origin.distance_to(lower.origin)
	var second_length := lower.origin.distance_to(tip.origin)
	if first_length < 0.00001 or second_length < 0.00001:
		return NAN
	var target_skeleton := world.affine_inverse() * target_world
	var palm_length := rig.contact_offset_for_slot(hand).origin.length() * tip_scale
	var excess := upper.origin.distance_to(target_skeleton) - (first_length + second_length + palm_length)
	return excess * world_scale * 100.0


func _uniform_scale(basis: Basis) -> float:
	var scale := basis.x.length()
	if scale < 0.00001 or absf(basis.y.length() - scale) > 0.0001 \
			or absf(basis.z.length() - scale) > 0.0001:
		return NAN
	var unit := basis.orthonormalized()
	if absf(basis.x.dot(basis.y)) > 0.0001 or absf(basis.x.dot(basis.z)) > 0.0001 \
			or absf(basis.y.dot(basis.z)) > 0.0001 or not unit.is_finite():
		return NAN
	return scale


func _step(count: int) -> void:
	for _index in count:
		await physics_frame


func _check(condition: bool, message: String) -> bool:
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)
	return condition
