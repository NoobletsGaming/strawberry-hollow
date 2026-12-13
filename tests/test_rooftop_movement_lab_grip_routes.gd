extends SceneTree

## Exercises collision-backed Movement Lab grips on Rooftop Gym geometry.

const LAB_HELPERS := preload("res://tests/movement_lab_test_helpers.gd")
const WALL_MOTION := preload("res://features/runner/climbing/wall_climb_motion.gd")
const WALL_GEOMETRY := preload("res://features/runner/climbing/wall_climb_geometry.gd")
const MAX_CONTACT_ERROR := 0.03

var gym: Node3D
var lab: Node3D
var runner: ParkourController
var _skeleton: Skeleton3D
var _samples: Dictionary = {}
var _failures := 0
var _sample_root: Node
var _corner_frames := 0
var _corner_gaps := 0
var _corner_overlaps: Dictionary = {}
var _corner_shoes: Dictionary = {}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1280, 720)
	gym = await LAB_HELPERS.open_gym(self)
	if not _check(gym != null, "Rooftop Gym loads for the Movement Lab grip checks"):
		quit(1)
		return
	lab = LAB_HELPERS.lab(gym)
	runner = LAB_HELPERS.runner(gym)
	if not _check(lab != null and runner != null, "Gym provides its production runner and Movement Lab"):
		gym.queue_free()
		quit(1)
		return
	LAB_HELPERS.set_profile(runner, true)
	_skeleton = runner.pose_mod.get_skeleton()
	_skeleton.skeleton_updated.connect(_sample_loaded_limbs)
	await _ticks(15)
	print("MOVEMENT LAB PROFILE ", runner.adaptive_grounded_movement, " ", root.size, " ",
		RenderingServer.get_current_rendering_method(), " ", RenderingServer.get_current_rendering_driver_name())
	_check(runner.adaptive_grounded_movement, "The test selects Adaptive on the shared Gym runner")
	await _verify_traversal()
	_skeleton.skeleton_updated.disconnect(_sample_loaded_limbs)
	gym.queue_free()
	await process_frame
	quit(int(_failures > 0))


func _verify_traversal() -> void:
	for footing in ["rail", "press", "free"]:
		await _test_wrap("OutsideSeam", "Outside", Vector2.RIGHT, footing)
		await _test_wrap("InsideSeam", "Inside", Vector2.LEFT, footing)
	await _test_branch_underholds()
	await _test_grip("FixedGrip", "FixedCourseGripControl", false)
	await _test_grip("MovingGrip", "CourseMovingGrip", true)


func _test_wrap(start_name: String, side: String, direction: Vector2, footing: String) -> void:
	if not await _reset_to(start_name):
		return
	var fixture := lab.get_node("FixtureRoutes/SeamRoutes/" + side + "Wrap")
	var label := side + " " + footing
	# Bare panels permit a vertical press. Leave only the caps to test free legs.
	for body in fixture.get_children():
		if ("Brace" in body.name and footing != "rail") or ("Cap" not in body.name and footing == "free"):
			body.fixture_collision_enabled = false
			body.visible = false
	_check(not fixture.is_in_group(&"climbable_wall") and not fixture.has_method(&"get_climb_capability")
		and fixture.get_children().all(func(body: Node) -> bool: return not WALL_GEOMETRY.owns_collider(body)),
		"%s wrap uses untagged collision bodies without corner hints" % label)
	_begin_sampling(lab)
	_corner_frames = 0
	_corner_gaps = 0
	_corner_overlaps.clear()
	_corner_shoes.clear()
	await _ticks(12)
	if not _check(await _mount_with_input(Vector2.UP, false, 50),
			"%s wrap catches from the approach without Jump" % label):
		return
	await _ticks(22)
	var motion := runner._wall_climb
	_check(motion.phase == WALL_MOTION.Phase.HOLD and motion._wall_capability() == null
		and motion.frame.z.dot(Vector3.BACK) > 0.99,
		"%s wrap settles on the front face without a capability" % label)
	var crossed_seam := false
	var cancelled := false
	var arrived := false
	var returning := false
	var complete := false
	var arrival := Vector3.ZERO
	runner.chibi_input.set_touch_move(direction)
	for tick in 520:
		var previous := runner.global_position
		await _ticks(1)
		if not runner.is_wall_climbing() or not motion._point_clear(runner.global_position) \
				or previous.distance_to(runner.global_position) > 0.06:
			break
		if motion.phase == WALL_MOTION.Phase.CORNER and footing == "rail" and not cancelled:
			var source := motion._start
			await _ticks(10)
			runner.chibi_input.set_touch_move(-direction)
			var reversing := false
			for step in 18:
				previous = runner.global_position
				await _ticks(1)
				if motion.phase == WALL_MOTION.Phase.HOLD:
					break
				reversing = motion._corner_reversing and motion._point_clear(runner.global_position) \
					and previous.distance_to(runner.global_position) < 0.06
				if not reversing:
					break
			cancelled = reversing and motion.phase == WALL_MOTION.Phase.HOLD \
				and source.distance_to(runner.global_position) < 0.003 and motion.frame.z.dot(Vector3.BACK) > 0.99
			_check(cancelled, "%s early reversal retraces the curve to the original stance" % label)
			if not cancelled:
				break
			runner.chibi_input.set_touch_move(direction)
			continue
		if motion.phase != WALL_MOTION.Phase.HOLD:
			continue
		if not arrived and motion.frame.z.dot(Vector3.BACK) > 0.99:
			if motion.contacts[0].get("collider") == fixture.get_node(side + "FrontCap") \
					and motion.contacts[1].get("collider") == fixture.get_node(side + "FrontCapEast"):
				crossed_seam = true
		elif not arrived and motion.frame.z.dot(Vector3.RIGHT) > 0.99:
			arrival = runner.global_position
			arrived = true
		elif arrived and not returning and (runner.global_position - arrival).dot(Vector3.FORWARD * direction.x) > 0.45:
			returning = true
			runner.chibi_input.set_touch_move(-direction)
		elif returning and motion.frame.z.dot(Vector3.BACK) > 0.99:
			complete = true
			break
	_release_inputs()
	_check(complete and (direction == Vector2.LEFT or crossed_seam),
		"%s traverses the seam, clears the swept turn, continues and returns" % label)
	_check(_corner_frames > 0 and _corner_gaps == 0 and _corner_overlaps.size() == 2,
		"%s has continuous live hand support, overlap in both directions and clear body probes (%d frames, %d misses)"
		% [label, _corner_frames, _corner_gaps])
	if footing == "free":
		_check(_samples.keys().all(func(key: Array) -> bool: return key[2] < 2),
			"%s keeps both shoes free without a surface" % label)
	else:
		_check(_corner_shoes.has(&"lip" if footing == "rail" else &"wall_press"),
			"%s uses collision-backed shoe contacts during the turn" % label)
	if complete and direction == Vector2.RIGHT and footing == "rail":
		await _test_blocked_corner(false)
		await _test_blocked_corner(true)
		_check(_corner_gaps == 0, "Blocked turns retain a reachable hand until recovery or release")
	_end_sampling(label + " wrap", 10, footing != "free")


func _test_blocked_corner(after_catch: bool) -> void:
	var motion := runner._wall_climb
	runner.chibi_input.set_touch_move(Vector2.RIGHT)
	for tick in 30:
		await _ticks(1)
		if motion.phase == WALL_MOTION.Phase.CORNER:
			break
	if not _check(motion.phase == WALL_MOTION.Phase.CORNER, "Enter the outside corner before adding a blocker"):
		_release_inputs()
		return
	var source := motion._start
	await _ticks(24 if after_catch else 5)
	var blocker := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.04, 0.24, 0.04)
	collision.shape = box
	blocker.add_child(collision)
	lab.add_child(blocker)
	var ahead := Vector3.FORWARD if after_catch else Vector3.RIGHT
	blocker.global_position = runner.global_position + Vector3.UP * 0.7 + ahead * 0.35
	var reversed := false
	for tick in 26:
		await _ticks(1)
		reversed = reversed or motion._corner_reversing
		if motion.phase != WALL_MOTION.Phase.CORNER:
			break
	_release_inputs()
	if after_catch:
		_check(not reversed and not runner.is_wall_climbing() and not runner.get_contact_snapshot().active,
			"A blocked landing releases cleanly after the receiving hand takes weight")
	else:
		_check(reversed and motion.phase == WALL_MOTION.Phase.HOLD and runner.global_position.distance_to(source) < 0.003,
			"A blocker before commitment returns Chibi to the planted source")
	blocker.queue_free()
	await _ticks(2)
	if after_catch:
		_check(runner.velocity.y < 0.0, "The released runner falls clear of the blocker")
		# #123 reproduces the reset race before the extra settling window.
		if not OS.get_cmdline_user_args().has("--immediate-fall-reset"):
			await _ticks(30)


func _test_branch_underholds() -> void:
	if not await _reset_to("BranchUnderside"):
		return
	var branch := lab.get_node("FixtureRoutes/BranchGripAssembly")
	_begin_sampling(branch)
	await _ticks(12)
	var approach := Vector2(0.5, -1.0).normalized()
	runner.chibi_input.set_touch_move(approach)
	await _ticks(12)
	if not _check(await _mount_with_input(approach, true, 50),
			"Forward-right and Jump catch the Movement Lab branch"):
		return
	await _ticks(22)
	_check(_count_branch_hands(&"BranchUnderholdLower") >= 1,
		"The first branch catch loads a collision-backed underside hand")
	# Up plus a new Jump is the same climb action used on the existing route.
	runner.chibi_input.set_touch_move(Vector2.UP)
	runner.chibi_input.set_touch_jump(true)
	await _ticks(2)
	runner.chibi_input.set_touch_jump(false)
	await _ticks(28)
	_release_inputs()
	await _ticks(13)
	_check(runner._wall_climb.phase == WALL_MOTION.Phase.HOLD
		and _count_branch_hands(&"BranchUnderholdUpper") == 2,
		"Up and Jump transfer from the lower underside to two hands on the upper underside")
	_end_sampling("Branch underside transfer", 10)
	runner.chibi_input.set_touch_move(Vector2.DOWN)
	await _ticks(2)
	runner.chibi_input.set_touch_jump(true)
	await _ticks(2)
	_release_inputs()
	await _ticks(6)
	_check(not runner.is_wall_climbing() and runner.velocity.y < 0.0
		and not runner.get_contact_snapshot().active,
		"Down and Jump release the upper grip into a normal fall")
	var span := lab.get_node("FixtureRoutes/StoneArch/SmoothSpan") as Node3D
	var below_span := span.global_position + Vector3.DOWN * 0.25
	var offers := WALL_GEOMETRY.find_adaptive_underside_contacts(runner, below_span, 0.56, Vector3.BACK)
	_check(not offers.any(func(contact: Dictionary) -> bool: return contact.get("collider") == span),
		"The broad smooth Movement Lab arch offers no unsupported underside grip")


func _count_branch_hands(body_name: StringName) -> int:
	var count := 0
	for limb in 2:
		var contact: Dictionary = runner._wall_climb.contacts[limb]
		var body := contact.get("collider") as Node3D
		if is_instance_valid(body) and body.name == body_name \
				and contact.get("contact_kind") == &"underside" \
				and WALL_GEOMETRY.validate_adaptive_contact(runner, contact):
			count += 1
	return count


func _test_grip(start_name: String, fixture_name: String, moving: bool) -> void:
	lab.call("reset_dynamic_fixtures")
	if not await _reset_to(start_name):
		return
	var fixture := lab.get_node("FixtureRoutes/Moving/" + fixture_name) as Node3D
	_begin_sampling(fixture)
	await _ticks(12)
	runner.chibi_input.set_touch_move(Vector2.UP)
	await _ticks(12)
	if not _check(await _mount_with_input(Vector2.UP, true, 46),
			"%s catches from its Movement Lab start using movement and Jump" % fixture_name):
		return
	for tick in 30:
		if runner._wall_climb.phase == WALL_MOTION.Phase.HOLD:
			break
		await _ticks(1)
	if not _check(runner._wall_climb.phase == WALL_MOTION.Phase.HOLD,
			"%s reaches a settled grip" % fixture_name):
		return
	var start := runner.global_position
	var local_start := fixture.to_local(start)
	var fixture_start := fixture.global_transform
	var worst_local := 0.0
	var arc := 0.0
	var travel := 0.0
	var stayed := 0
	var release := false
	var latest_position := start
	for tick in 140 if moving else 85:
		await _ticks(1)
		if not runner.is_wall_climbing():
			release = true
			break
		stayed += 1
		worst_local = maxf(worst_local, fixture.to_local(runner.global_position).distance_to(local_start))
		arc = maxf(arc, absf(fixture_start.basis.x.angle_to(fixture.global_basis.x)))
		travel = maxf(travel, start.distance_to(runner.global_position))
		latest_position = runner.global_position
	print("GRIP ", fixture_name, " settled_ticks=", stayed, " local_error=", worst_local,
		" travel=", travel, " yaw_arc=", rad_to_deg(arc), " release=", release,
		" latest_position=", latest_position, " after=", runner.global_position)
	_end_sampling(fixture_name, 5)
	if moving:
		_check(travel > 0.20 and arc > deg_to_rad(2.0) and worst_local <= 0.03,
			"The anchored capsule follows both translation and rotation")
		var blocker := lab.get_node("FixtureRoutes/Moving/CourseMovingGripBlocker")
		var hit := KinematicCollision3D.new()
		var blocked := runner.test_move(runner.global_transform, Vector3.RIGHT * 0.10, hit)
		var hit_body := hit.get_collider() as Node if blocked else null
		_check(hit_body != null and (hit_body == blocker or blocker.is_ancestor_of(hit_body)),
			"The real Movement Lab blocker intercepts the capsule at the release point")
		await _ticks(4)
		_check(release and runner.current_state == "Locomotion" and runner.velocity.y < 0.0
			and not runner.get_contact_snapshot().active and runner.global_position.y < latest_position.y,
			"The moving grip releases into normal falling and clears the loaded hands")
	else:
		_check(not release and travel <= 0.03,
			"The matched fixed grip stays supported over the same interval")


func _mount_with_input(input: Vector2, jump: bool, max_ticks: int) -> bool:
	runner.chibi_input.set_touch_move(input)
	if jump:
		runner.chibi_input.set_touch_jump(true)
	for tick in max_ticks:
		if tick == 2 and jump:
			runner.chibi_input.set_touch_jump(false)
		await _ticks(1)
		if runner.is_wall_climbing():
			_release_inputs()
			return true
	_release_inputs()
	return false


func _begin_sampling(fixture: Node) -> void:
	_samples.clear()
	_sample_root = fixture


func _end_sampling(case_name: String, min_samples: int, require_shoe: bool = false) -> void:
	_sample_root = null
	var hand_count := 0
	var shoe_count := 0
	var worst := 0.0
	for key: Array in _samples:
		var stat: Vector2 = _samples[key]
		if key[2] < 2:
			hand_count += int(stat.x)
		else:
			shoe_count += int(stat.x)
		worst = maxf(worst, stat.y)
		print("%s %s %s limb=%d count=%d max=%.4f m"
			% [case_name, WALL_MOTION.Phase.keys()[key[0]], key[1], key[2], int(stat.x), stat.y])
	_check(hand_count >= min_samples and worst <= MAX_CONTACT_ERROR
		and (not require_shoe or shoe_count > 0),
		"%s stays within 3 cm on sampled loaded limbs (%d hands, %d shoes, %.4f m)"
		% [case_name, hand_count, shoe_count, worst])


func _reset_to(start_name: String) -> bool:
	_release_inputs()
	var start := LAB_HELPERS.route_start(lab, start_name)
	if not _check(start != null, "Movement Lab provides the %s start" % start_name):
		return false
	LAB_HELPERS.respawn_at(runner, start)
	await _ticks(6)
	return _check(runner.is_on_floor(), "%s reset lands on its authored floor" % start_name)


func _sample_loaded_limbs() -> void:
	if not is_instance_valid(_sample_root) or not runner.is_wall_climbing():
		return
	var pose := runner.pose_mod
	var drawn_transform := _skeleton.get_global_transform_interpolated()
	var motion := runner._wall_climb
	var turning := motion.phase == WALL_MOTION.Phase.CORNER
	var live_hands := 0
	for limb in 4:
		var support: Node3D = pose._wall_locked_supports[limb]
		if not pose._wall_limb_locked[limb] or not is_instance_valid(support):
			continue
		if support != _sample_root and not _sample_root.is_ancestor_of(support):
			continue
		var chain: PackedInt32Array = pose._arms[limb].bones if limb < 2 else pose._leg_bones[limb - 2]
		var actual := drawn_transform * _skeleton.get_bone_global_pose(chain[2]).origin
		var target: Transform3D = support.get_global_transform_interpolated() * pose._wall_locked_frames[limb]
		var error := actual.distance_to(target.origin)
		if turning:
			var loaded := false
			for contact: Dictionary in [motion.contacts[limb], motion._planned[limb]]:
				if contact.get("collider") != support or motion._tip(contact, limb).distance_to(target.origin) > 0.001:
					continue
				if WALL_GEOMETRY.validate_adaptive_contact(runner, contact):
					loaded = true
					if limb < 2:
						live_hands += 1
					else:
						_corner_shoes[contact["contact_kind"]] = true
					break
			if not loaded:
				_corner_gaps += 1
		var key := [motion.phase, String(support.name), limb]
		var stats: Vector2 = _samples.get(key, Vector2.ZERO)
		_samples[key] = Vector2(stats.x + 1.0, maxf(stats.y, error))

	if turning:
		_corner_frames += 1
		if live_hands == 0:
			_corner_gaps += 1
		if live_hands == 2 and absf(motion.get_contact_snapshot().progress - 0.5) <= 0.05:
			_corner_overlaps[motion.frame.z] = true
		var probe := PhysicsPointQueryParameters3D.new()
		probe.collision_mask = 1
		probe.exclude = [runner.get_rid()]
		for bone in [pose._pelvis_bone, pose._spine_bone, pose._head_bone]:
			probe.position = drawn_transform * _skeleton.get_bone_global_pose(bone).origin
			if not runner.get_world_3d().direct_space_state.intersect_point(probe, 1).is_empty():
				_corner_gaps += 1


func _release_inputs() -> void:
	if is_instance_valid(runner):
		runner.chibi_input.set_touch_move(Vector2.ZERO)
		runner.chibi_input.set_touch_jump(false)


func _ticks(count: int) -> void:
	for _tick in count:
		await physics_frame


func _check(result: bool, message: String) -> bool:
	print("PASS: " + message if result else "FAIL: " + message)
	if not result:
		_failures += 1
	return result
