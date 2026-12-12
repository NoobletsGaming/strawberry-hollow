extends SceneTree

const RUNNER_SCENE := preload("res://features/runner/chibi_runner.tscn")
const GEOMETRY := preload("res://features/runner/climbing/wall_climb_geometry.gd")
const MOTION := preload("res://features/runner/climbing/wall_climb_motion.gd")

var _failures := 0
var _runner: ParkourController
var _support: AnimatableBody3D
var _wall_hand_samples := 0
var _wall_hand_worst_error := 0.0
var _wall_hand_worst_context := ""
var _branch_hand_samples := 0
var _branch_hand_worst_error := 0.0
var _branch_hand_worst_context := ""
var _support_local_body_worst_error := 0.0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	Engine.physics_ticks_per_second = 60
	var fixture := Node3D.new()
	fixture.name = "AdaptiveWallMotionTestFixture"
	root.add_child(fixture)
	_add_static_box(fixture, Vector3(0.0, -0.15, 0.0), Vector3(10.0, 0.30, 10.0))
	_support = AnimatableBody3D.new()
	_support.name = "UntaggedMovingWallLip"
	_support.collision_layer = 1
	_support.collision_mask = 1
	_support.sync_to_physics = true
	_support.position = Vector3(0.0, 0.8, -0.1)
	var support_shape := CollisionShape3D.new()
	var support_box := BoxShape3D.new()
	support_box.size = Vector3(2.8, 1.6, 0.2)
	support_shape.shape = support_box
	_support.add_child(support_shape)
	fixture.add_child(_support)
	_runner = RUNNER_SCENE.instantiate() as ParkourController
	fixture.add_child(_runner)
	await _frames(12)
	_runner.reset_for_respawn(Vector3(0.0, 0.66, 0.58))
	_runner.adaptive_grounded_movement = false
	await _frames(1)
	var baseline_mounted := _runner._try_mount_wall(Vector3.FORWARD, true)
	_check(not baseline_mounted,
		"Baseline keeps rejecting untagged wall geometry at the same approach")
	_runner.adaptive_grounded_movement = true
	_check(_runner.pose_mod != null, "The production runner exposes its climbing rig")
	var mounted := _runner._try_mount_wall(Vector3.FORWARD, true)
	if not mounted:
		var offsets: Array[Vector3] = _runner.pose_mod.get_wall_climb_limb_offsets()
		var exact_center := _runner.global_position + Vector3.UP * (
			(offsets[0].y + offsets[1].y) * 0.5 + 0.11
		)
		var face := GEOMETRY.find_adaptive_face(_runner, Vector3.FORWARD, 0.83)
		var contacts: Array[Dictionary] = GEOMETRY.find_adaptive_contacts(
			_runner, face, exact_center, 0.56
		)
		var motion = _runner._wall_climb
		motion._adaptive_surface = true
		motion._face = face
		motion.frame = Basis(face["right"], face["up"], face["normal"]).orthonormalized()
		var pick := motion._select_stance(contacts, exact_center, Vector3.ZERO, false, false, false, null, INF)
		print("Adaptive mount diagnostics: center=%s contacts=%d pick=%s lengths=%s" % [
			exact_center, contacts.size(), pick, _runner.pose_mod.get_wall_climb_limb_lengths()
		])
		if not contacts.is_empty():
			var candidate: Dictionary = contacts[0]
			var feet := motion._feet_for_grip(candidate["point"], 0)
			print("Candidate=%s target=%s feet=%s clear=%s reach=%s path=%s live=%s" % [
				candidate, motion._tip(candidate, 0), feet, motion._point_clear(feet),
				motion._can_reach(candidate, 0, feet),
				motion._clear_path(feet, false, false, candidate["point"], exact_center),
				motion._contact_is_live(candidate)
			])
			for side in 2:
				var side_feet := motion._feet_for_grip(candidate["point"], side)
				var hands: Array[Dictionary] = motion._make_hand_contacts(candidate, contacts, side_feet, side)
				print("Pair probe side=%d feet=%s reach=%s path=%s hand_count=%d hands=%s" % [
					side, side_feet, motion._can_reach(candidate, side, side_feet),
					motion._point_clear(side_feet) and motion._clear_path(
						side_feet, false, false, candidate["point"], exact_center
					), int(not hands[0].is_empty()) + int(not hands[1].is_empty()),
					[hands[0].get("point"), hands[1].get("point")]
				])
	_check(mounted, "Adaptive attaches the production runner to an untagged collision wall")
	if mounted:
		await _frames(24)
		var motion = _runner._wall_climb
		_check(motion.phase == MOTION.Phase.HOLD,
			"The production climb settles into a supported hold on the untagged lip")
		var contact := _accepted_support_contact(motion)
		_check(not contact.is_empty() and contact.get("collider") == _support,
			"The accepted hand or shoe remains linked to the moving collision support")
		if not contact.is_empty():
			var skeleton := _runner.pose_mod.get_skeleton()
			var wall_sampler := _sample_locked_hand.bind(motion, _support, _runner.pose_mod, false)
			skeleton.skeleton_updated.connect(wall_sampler)
			var old_point: Vector3 = contact["point"]
			var body_local_anchor := _support.global_transform.affine_inverse() * _runner.global_position
			for _tick in 18:
				_support.position += Vector3(0.10 / 18.0, 0.0, 0.02 / 18.0)
				_support.rotation.y += 0.45 / 18.0
				await physics_frame
				await process_frame
				var expected_runner_position := _support.global_transform * body_local_anchor
				_support_local_body_worst_error = maxf(
					_support_local_body_worst_error,
					_runner.global_position.distance_to(expected_runner_position)
				)
			var updated_contact := _accepted_support_contact(motion)
			_check(not updated_contact.is_empty()
				and GEOMETRY.validate_adaptive_contact(_runner, updated_contact),
				"The accepted support remains collision-live as its body translates and rotates")
			if not updated_contact.is_empty():
				var local_point: Vector3 = updated_contact["support_local_point"]
				var expected_point := _support.to_global(local_point)
				var follows_point := (updated_contact["point"] as Vector3).distance_to(expected_point) < 0.001
				var moved_point := (updated_contact["point"] as Vector3).distance_to(old_point) > 0.01
				if not follows_point or not moved_point:
					print("Support contact diagnostics: contact=%s expected=%s old=%s follows=%s moved=%s" % [
						updated_contact["point"], expected_point, old_point, follows_point, moved_point
					])
				_check(follows_point and moved_point,
					"Climb motion follows the same support-local point after movement")
			_runner._wall_climb.present(_runner.pose_mod)
			var locked_limb := -1
			for limb in 4:
				if _runner.pose_mod._wall_locked_supports[limb] == _support:
					locked_limb = limb
					break
			_check(locked_limb >= 0,
				"The loaded contact reaches the render pose as a support-local lock")
			if locked_limb >= 0:
				var locked_frame: Transform3D = _runner.pose_mod._wall_locked_frames[locked_limb]
				var locked_target := _support.get_global_transform_interpolated() * locked_frame
				var locked_contact: Dictionary = motion.contacts[locked_limb]
				var expected_target: Vector3 = motion._tip(locked_contact, locked_limb)
				_check(locked_target.origin.distance_to(expected_target) < 0.025,
					"The render lock origin matches the accepted wrist or ankle target")
			skeleton.skeleton_updated.disconnect(wall_sampler)
			print("Adaptive wall hand bones: %d samples, max %.4f m" % [
				_wall_hand_samples, _wall_hand_worst_error
			])
			print("Adaptive wall worst hand sample: %s" % _wall_hand_worst_context)
			_check(_wall_hand_samples >= 8 and _wall_hand_worst_error <= 0.03,
				"The loaded wall hand bone follows its interpolated support frame within 3 cm")
			print("Adaptive wall support-local capsule error: %.4f m" % _support_local_body_worst_error)
			_check(_support_local_body_worst_error <= 0.005,
				"The production capsule follows sustained support translation and rotation in the same body frame")

	await _check_directional_branch_catch(fixture)
	fixture.queue_free()
	await _frames(2)
	if _failures == 0:
		print("PASS: adaptive wall climb motion checks")
	else:
		push_error("%d adaptive wall climb motion check(s) failed" % _failures)
	quit(_failures)


func _accepted_support_contact(motion) -> Dictionary:
	for limb in 4:
		for contact in [motion.contacts[limb], motion._planned[limb]]:
			if not contact.is_empty() and contact.get("collider") == _support:
				return contact
	return {}


func _check_directional_branch_catch(fixture: Node3D) -> void:
	var branch := AnimatableBody3D.new()
	branch.name = "AdaptiveBranchUnderside"
	branch.collision_layer = 1
	branch.collision_mask = 1
	branch.sync_to_physics = true
	branch.position = Vector3(3.0, 1.42, -0.65)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.2, 0.16, 0.16)
	shape.shape = box
	branch.add_child(shape)
	var upper_shape := CollisionShape3D.new()
	upper_shape.position.y = 0.60
	var upper_box := BoxShape3D.new()
	upper_box.size = box.size
	upper_shape.shape = upper_box
	branch.add_child(upper_shape)
	fixture.add_child(branch)
	var branch_runner := RUNNER_SCENE.instantiate() as ParkourController
	fixture.add_child(branch_runner)
	await _frames(12)
	branch_runner.reset_for_respawn(Vector3(3.0, 0.66, 0.90))
	branch_runner.adaptive_grounded_movement = false
	await _frames(1)
	var baseline_attached := branch_runner._try_mount_wall(Vector3.FORWARD, false)
	_check(not baseline_attached, "Baseline rejects a branch underside without an authored wall face")
	branch_runner.adaptive_grounded_movement = true
	var approach := Vector2(0.5, -1.0).normalized()
	branch_runner.chibi_input.set_touch_move(approach)
	await _frames(12)
	branch_runner.chibi_input.set_touch_jump(true)
	var attached := false
	for tick in 50:
		if tick == 2:
			branch_runner.chibi_input.set_touch_jump(false)
		await _frames(1)
		if branch_runner.is_wall_climbing():
			attached = true
			break
	branch_runner.chibi_input.set_touch_move(Vector2.ZERO)
	branch_runner.chibi_input.set_touch_jump(false)
	_check(attached,
		"Forward-right movement plus Jump catches a real branch underside through normal controls")
	if not attached:
		var offsets: Array[Vector3] = branch_runner.pose_mod.get_wall_climb_limb_offsets()
		var center := branch_runner.global_position + Vector3.UP * (
			(offsets[0].y + offsets[1].y) * 0.5 + 0.11
		)
		var offers: Array[Dictionary] = GEOMETRY.find_adaptive_underside_contacts(
			branch_runner, center, 0.56, Vector3.BACK
		)
		print("Branch-catch diagnostics: grounded=%s root=%s center=%s offsets=%s offers=%d climb=%s" % [
			branch_runner.is_on_floor(), branch_runner.global_position, center, offsets,
			offers.size(), branch_runner._wall_climb.phase
		])
		for offer in offers:
			var face := branch_runner._wall_climb._face_from_underside_contact(offer)
			print("Branch offer=%s side_frame_live=%s" % [
				offer, not face.is_empty() and not GEOMETRY.resolve_adaptive_face(branch_runner, face).is_empty()
			])
	if not attached:
		branch_runner.queue_free()
		branch.queue_free()
		return
	await _frames(22)
	var motion = branch_runner._wall_climb
	_check(motion.phase == MOTION.Phase.HOLD,
		"The branch catch settles in a supported hold")
	var underside_hand := -1
	for limb in 2:
		var contact: Dictionary = motion.contacts[limb]
		if contact.get("collider") == branch and contact.get("contact_kind") == &"underside":
			underside_hand = limb
			_check((contact["top_normal"] as Vector3).dot(Vector3.DOWN) > 0.90
				and absf((contact["normal"] as Vector3).y) < 0.10,
				"The branch hand uses downward purchase with a horizontal side frame")
			_check(GEOMETRY.validate_adaptive_contact(branch_runner, contact),
				"The underside purchase and its side frame both remain collision-validated")
		break
	_check(underside_hand >= 0, "The loaded hand is assigned to the branch underside")
	for limb in [2, 3]:
		_check(motion.contacts[limb].get("contact_kind") != &"underside",
			"An underside handhold is never assigned as a shoe brace")
	var skeleton := branch_runner.pose_mod.get_skeleton()
	var branch_sampler := _sample_locked_hand.bind(motion, branch, branch_runner.pose_mod, true)
	skeleton.skeleton_updated.connect(branch_sampler)
	for _tick in 24:
		await physics_frame
		branch.position.x += 0.001
		branch.rotation.y += 0.001
		await process_frame
	skeleton.skeleton_updated.disconnect(branch_sampler)
	print("Adaptive branch hand bones: %d samples, max %.4f m" % [
		_branch_hand_samples, _branch_hand_worst_error
	])
	print("Adaptive branch worst hand sample: %s" % _branch_hand_worst_context)
	_check(_branch_hand_samples >= 8 and _branch_hand_worst_error <= 0.03,
		"The branch hand bone remains within 3 cm of the interpolated moving support frame")
	branch_runner.chibi_input.set_touch_move(Vector2.UP)
	branch_runner.chibi_input.set_touch_jump(true)
	await _frames(2)
	branch_runner.chibi_input.set_touch_jump(false)
	var upper_transfer_started: bool = motion.phase in [MOTION.Phase.REACH, MOTION.Phase.JUMP]
	var upper_transfer_completed := false
	var upper_target_seen := false
	await _frames(28)
	branch_runner.chibi_input.set_touch_move(Vector2.ZERO)
	await _frames(13)
	for limb in 2:
		var contact: Dictionary = motion.contacts[limb]
		var target: Dictionary = motion._planned[limb]
		if (not contact.is_empty() and (contact["point"] as Vector3).y > 1.70) \
				or (not target.is_empty() and (target["point"] as Vector3).y > 1.70):
			upper_target_seen = true
	upper_transfer_completed = motion.phase == MOTION.Phase.HOLD and upper_target_seen \
		and branch_runner.current_state == "Climbing"
	_check(upper_transfer_started and upper_transfer_completed
		and branch_runner.current_state == "Climbing",
		"Current Up+Jump input transfers the production runner hand-to-hand to the second real underside grip")
	if not upper_transfer_completed:
		print("Underside transfer diagnostics: state=%s phase=%s hand=%s planned=%s input=%s" % [
			branch_runner.current_state, motion.phase,
			motion.contacts, motion._planned, branch_runner.chibi_input.move_vec
		])
	var held_branch_contact: Dictionary = motion.contacts[underside_hand].duplicate(true)
	branch.queue_free()
	await _frames(2)
	_check(GEOMETRY.resolve_adaptive_contact(branch_runner, held_branch_contact).is_empty(),
		"A removed underside body no longer resolves as a support")
	_check(branch_runner.current_state == "Locomotion" and not branch_runner.is_wall_climbing(),
		"Removing the last underside handhold releases the production runner")
	branch_runner.queue_free()
	await _frames(2)


func _sample_locked_hand(motion, support: Node3D, pose: ChibiPoseModifier, branch_sample: bool) -> void:
	if motion.phase != MOTION.Phase.HOLD or pose._wall_pose_blend < 0.90:
		return
	var skeleton := pose.get_skeleton()
	if skeleton == null:
		return
	var skeleton_world := skeleton.get_global_transform_interpolated()
	for limb in 2:
		if pose._wall_locked_supports[limb] != support or pose._wall_weights[limb] < 0.90:
			continue
		var actual := skeleton_world * skeleton.get_bone_global_pose(pose._arms[limb].bones[2])
		var expected := support.get_global_transform_interpolated() * pose._wall_locked_frames[limb]
		var error := actual.origin.distance_to(expected.origin)
		var upper := skeleton_world * skeleton.get_bone_global_pose(pose._arms[limb].bones[0])
		var lower := skeleton_world * skeleton.get_bone_global_pose(pose._arms[limb].bones[1])
		var chain_reach := upper.origin.distance_to(lower.origin) + lower.origin.distance_to(actual.origin)
		var requested_reach := upper.origin.distance_to(expected.origin)
		var context := "phase=%s limb=%d error=%.4f target_reach=%.4f chain_reach=%.4f actual=%s expected=%s" % [
			motion.phase, limb, error, requested_reach, chain_reach, actual.origin, expected.origin
		]
		if branch_sample:
			_branch_hand_samples += 1
			if error > _branch_hand_worst_error:
				_branch_hand_worst_error = error
				_branch_hand_worst_context = context
		else:
			_wall_hand_samples += 1
			if error > _wall_hand_worst_error:
				_wall_hand_worst_error = error
				_wall_hand_worst_context = context


func _add_static_box(parent: Node3D, position: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = position
	body.collision_layer = 1
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	parent.add_child(body)
	return body


func _frames(count: int) -> void:
	for _index in count:
		await physics_frame


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: %s" % message)
	else:
		_failures += 1
		push_error("FAIL: %s" % message)
