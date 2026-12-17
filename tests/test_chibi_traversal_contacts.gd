extends "res://tests/sandboxed_test.gd"
## Live New Chibi producers in the Rooftop Gym. Hand alignment is measured here
## for checkpoint 5; target placement and timing are not inferred from IK error.

const GYM := preload("res://levels/rooftop_gym/rooftop_gym_new_chibi.tscn")
const HANDS: Array[StringName] = [
	ShSupportTarget.SLOT_LEFT_HAND, ShSupportTarget.SLOT_RIGHT_HAND
]

var _gym: Node3D
var _actor: ShCharacter3D
var _traversal: ShTraversalController
var _receiver: ShPoseReceiver
var _modifier: ShPoseModifier3D
var _failures := 0
var _route_support: Node3D
var _pose_stats: Dictionary = {}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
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
	_modifier.use_physics_interpolation = false
	_modifier.modification_processed.connect(_on_pose_processed)
	await _bar_route("VaultBar_Low", ShTraversalOffer.Kind.VAULT_KONG)
	await _bar_route("VaultBar_Med", ShTraversalOffer.Kind.VAULT_SPEED)
	await _bar_route("VaultBar_High", ShTraversalOffer.Kind.MANTLE)
	await _ledge_route()
	await _wall_route()
	print("Traversal producer checks: %d failures" % _failures)
	quit(1 if _failures else 0)


func _bar_route(bar_name: String, kind: ShTraversalOffer.Kind) -> void:
	var bar := _gym.get_node_or_null("Zone1_FlowAndSlides/" + bar_name) as Node3D
	if not _check(bar != null, bar_name + " exists"):
		return
	_route_support = bar
	_pose_stats.clear()
	_actor.clear_intent()
	_actor.reset_to(Transform3D(Basis.IDENTITY, Vector3(bar.global_position.x, 0.0, bar.global_position.z + 1.15)))
	await _step(6)
	var stats := _new_stats()
	for frame in 65:
		_actor.set_intent(Vector3.FORWARD, frame >= 4 and frame <= 8, false)
		await physics_frame
		await process_frame
		if _traversal.get_active_kind() == kind:
			_sample(kind, bar, stats)
	_actor.clear_intent()
	await _step(10)
	_finish_stats(bar_name, kind, stats)
	_check(_receiver.slot_target(HANDS[0]) == null and _receiver.slot_target(HANDS[1]) == null,
		bar_name + " releases hand targets")


func _ledge_route() -> void:
	var ledge := _gym.get_node_or_null("Zone2_WallRunAndLedges/LedgeFlat_180") as Node3D
	if not _check(ledge != null, "LedgeFlat_180 exists"):
		return
	_route_support = ledge
	_pose_stats.clear()
	_actor.clear_intent()
	_actor.reset_to(Transform3D(Basis.IDENTITY, Vector3(ledge.global_position.x + 2.25, 0.0, ledge.global_position.z)))
	await _step(6)
	var hang_stats := _new_stats()
	var mantle_stats := _new_stats()
	for frame in 60:
		_actor.set_intent(Vector3.LEFT, frame >= 3 and frame <= 10, false)
		await physics_frame
		await process_frame
		if _traversal.get_active_kind() == ShTraversalOffer.Kind.LEDGE_HANG:
			_sample(ShTraversalOffer.Kind.LEDGE_HANG, ledge, hang_stats)
			break
	await _step(12)
	if _traversal.get_active_kind() == ShTraversalOffer.Kind.LEDGE_HANG:
		_sample(ShTraversalOffer.Kind.LEDGE_HANG, ledge, hang_stats)
	for frame in 60:
		_actor.set_intent(Vector3.LEFT, frame >= 1 and frame <= 4, false)
		await physics_frame
		await process_frame
		if _traversal.get_active_kind() == ShTraversalOffer.Kind.MANTLE:
			_sample(ShTraversalOffer.Kind.MANTLE, ledge, mantle_stats)
	_actor.clear_intent()
	await _step(10)
	_finish_stats("LedgeFlat_180 hang", ShTraversalOffer.Kind.LEDGE_HANG, hang_stats)
	_finish_stats("LedgeFlat_180 climb", ShTraversalOffer.Kind.MANTLE, mantle_stats)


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
		await process_frame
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


func _new_stats() -> Dictionary:
	return {"frames": 0, "loaded": 0, "samples": 0, "max_cm": 0.0, "worst_frame": -1}


func _sample(kind: ShTraversalOffer.Kind, support: Node3D, stats: Dictionary) -> void:
	stats.frames += 1
	var offer := _traversal.get("_active_offer") as ShTraversalOffer
	if not _check(offer != null and offer.get_support_node() == support, "Offer uses actual route support"):
		return
	for index in HANDS.size():
		var hand := HANDS[index]
		var release_progress := 0.80
		if kind == ShTraversalOffer.Kind.VAULT_KONG:
			release_progress = 0.66
		elif kind == ShTraversalOffer.Kind.VAULT_SPEED:
			release_progress = 0.68
		var released := kind != ShTraversalOffer.Kind.LEDGE_HANG \
			and _traversal.get_traversal_progress() >= release_progress
		var expected := kind != ShTraversalOffer.Kind.VAULT_SPEED or (
			(index == 0 and offer.hand_side < 0.0) or (index == 1 and offer.hand_side >= 0.0)
		)
		var target := _receiver.slot_target(hand)
		if released:
			_check(target == null, "Traversal releases target at the authored phase")
			continue
		if not expected:
			_check(target == null, "Speed vault leaves free hand unclaimed")
			continue
		if not _check(target != null and target.source == ShSupportTarget.Source.TRAVERSAL
				and target.get_support() == support, "Expected traversal hand target on route support"):
			continue
		var local := offer.hand_left_local if index == 0 else offer.hand_right_local
		_check(target.local_transform.is_equal_approx(local), "Receiver retains offer's support-local anchor")
		if _receiver.is_slot_loaded(hand):
			stats.loaded += 1
			var sample := _modifier.measure_slot_contact_world(hand)
			if not _check(sample.get("valid", false), "Loaded hand has a final rig sample"):
				continue
			stats.samples += 1
			var expected_world := support.global_transform * local.origin
			var error_cm := (sample["position"] as Vector3).distance_to(expected_world) * 100.0
			if error_cm > stats.max_cm:
				stats.max_cm = error_cm
				stats.worst_frame = Engine.get_physics_frames()


func _finish_stats(label: String, kind: ShTraversalOffer.Kind, stats: Dictionary) -> void:
	_check(stats.frames > 0 and stats.loaded > 0 and stats.samples == stats.loaded,
		label + " has observed loaded samples")
	print("%s | target frames %d | loaded %d / samples %d | max %.2f cm at physics frame %d (alignment review pending)" %
		[label, stats.frames, stats.loaded, stats.samples, stats.max_cm, stats.worst_frame])
	var loaded_hands := 0
	for hand in HANDS:
		var key := "%d/%s" % [kind, hand]
		var trace: Dictionary = _pose_stats.get(key, {})
		if trace.is_empty():
			_check(kind == ShTraversalOffer.Kind.VAULT_SPEED, label + " has post-modifier " + hand)
			print("%s / %s | no post-modifier loaded samples" % [label, hand])
			continue
		_check(trace.held > 0, label + " has held post-modifier samples for " + hand)
		if trace.held > 0:
			loaded_hands += 1
		print("%s / %s | held %d, first %.2f cm at %d, last %.2f cm at %d, >3cm %d, worst %.2f cm at frame %d, blended %d" %
			[label, hand, trace.held, trace.first_cm, trace.first_frame, trace.last_cm, trace.last_frame, trace.over,
				trace.worst_cm, trace.worst_frame, trace.blended])
		print("%s / %s | definitely unreachable %d, worst reach excess %.2f cm, >3cm without proven impossibility %d, unknown %d, transfers excluded %d" %
			[label, hand, trace.unreachable, trace.worst_excess_cm, trace.over_without_proof,
				trace.reach_unknown, trace.transfers])
	_check(loaded_hands == (1 if kind == ShTraversalOffer.Kind.VAULT_SPEED else 2),
		label + " has the expected number of post-modifier loaded hands")


## The modifier emits this after its ordered pose pass and post-write measurement.
## Read the active target in the same callback. Acquisition and release are
## reported separately from fully held contacts.
func _on_pose_processed() -> void:
	if not is_instance_valid(_route_support) or _traversal == null:
		return
	var kind := _traversal.get_active_kind()
	if kind == ShTraversalOffer.Kind.NONE:
		return
	for hand in HANDS:
		var target := _receiver.slot_effective_target(hand)
		if target == null or target.source != ShSupportTarget.Source.TRAVERSAL \
				or target.get_support() != _route_support:
			continue
		var key := "%d/%s" % [kind, hand]
		if not _pose_stats.has(key):
			_pose_stats[key] = {"held": 0, "blended": 0, "over": 0, "first_cm": 0.0,
				"last_cm": 0.0, "worst_cm": 0.0, "worst_frame": -1, "first_frame": -1,
				"last_frame": -1, "sample_frame": -1, "unreachable": 0, "worst_excess_cm": 0.0,
				"over_without_proof": 0, "reach_unknown": 0, "transfers": 0}
		var trace: Dictionary = _pose_stats[key]
		var frame := Engine.get_physics_frames()
		if trace.sample_frame == frame:
			continue
		trace.sample_frame = frame
		if _receiver.is_slot_transferring(hand):
			trace.transfers += 1
			continue
		if not _receiver.is_slot_loaded(hand) or _receiver.slot_weight(hand) < 0.999:
			trace.blended += 1
			continue
		var sample := _modifier.measure_slot_contact_world(hand)
		if not sample.get("valid", false):
			_check(false, "Post-modifier held hand has no sample")
			continue
		var expected := _route_support.global_transform * target.local_transform.origin
		var error_cm := (sample["position"] as Vector3).distance_to(expected) * 100.0
		if trace.held == 0:
			trace.first_cm = error_cm
			trace.first_frame = frame
		trace.held += 1
		trace.last_cm = error_cm
		trace.last_frame = frame
		if error_cm > 3.0:
			trace.over += 1
		var excess_cm := _reach_excess_cm(hand, _route_support.global_transform * target.local_transform.origin)
		if is_nan(excess_cm):
			trace.reach_unknown += 1
		elif excess_cm > 0.01:
			# A 0.01 cm margin avoids classifying floating-point noise as proof.
			trace.unreachable += 1
			trace.worst_excess_cm = maxf(trace.worst_excess_cm, excess_cm)
		if error_cm > 3.0 and (is_nan(excess_cm) or excess_cm <= 0.01):
			trace.over_without_proof += 1
		if error_cm > trace.worst_cm:
			trace.worst_cm = error_cm
			trace.worst_frame = Engine.get_physics_frames()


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
