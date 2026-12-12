extends SceneTree

## Exercises the authored Nature course grip route through the normal Atlas entry.

const COURSE_SCENE := "res://levels/nature_obstacle_course/nature_obstacle_course.tscn"
const TITLE_SCENE := "res://ui/menu/main_menu.tscn"
const WALL_MOTION := preload("res://features/runner/climbing/wall_climb_motion.gd")
const WALL_GEOMETRY := preload("res://features/runner/climbing/wall_climb_geometry.gd")
const MAX_CONTACT_ERROR := 0.03

var course: Node3D
var runner: ParkourController
var _skeleton: Skeleton3D
var _samples: Dictionary = {}
var _failures := 0
var _sample_root: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1280, 720)
	if not await _launch_course():
		quit(1)
		return
	runner = course.get_node("Runner") as ParkourController
	_skeleton = runner.pose_mod.get_skeleton()
	_skeleton.skeleton_updated.connect(_sample_loaded_limbs)
	await _ticks(15)
	print("COURSE PROFILE ", course.get_active_movement_profile(), " ", root.size, " ",
		RenderingServer.get_current_rendering_method(), " ", RenderingServer.get_current_rendering_driver_name())
	_check(course.get_active_movement_profile() == &"adaptive", "Normal Atlas launch activates Adaptive")
	await _verify_traversal()
	_skeleton.skeleton_updated.disconnect(_sample_loaded_limbs)
	course.queue_free()
	await process_frame
	quit(int(_failures > 0))


func _verify_traversal() -> void:
	await _test_branch_underholds()
	await _test_grip(&"fixed_grip_route", "FixedCourseGripControl", false)
	await _test_grip(&"moving_grip_route", "CourseMovingGrip", true)


func _test_branch_underholds() -> void:
	if not _reset_to(&"branch_underside_route"):
		return
	var branch := course.get_node("FixtureRoutes/BranchGripAssembly")
	_begin_sampling(branch)
	await _ticks(12)
	var approach := Vector2(0.5, -1.0).normalized()
	runner.chibi_input.set_touch_move(approach)
	await _ticks(12)
	if not _check(await _mount_with_input(approach, true, 50),
			"Forward-right and Jump catch the course branch"):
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
	var span := course.get_node("FixtureRoutes/StoneArch/SmoothSpan") as Node3D
	var below_span := span.global_position + Vector3.DOWN * 0.25
	var offers := WALL_GEOMETRY.find_adaptive_underside_contacts(runner, below_span, 0.56, Vector3.BACK)
	_check(not offers.any(func(contact: Dictionary) -> bool: return contact.get("collider") == span),
		"The broad smooth course arch offers no unsupported underside grip")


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


func _test_grip(checkpoint: StringName, fixture_name: String, moving: bool) -> void:
	if not _reset_to(checkpoint):
		return
	var fixture := course.get_node("FixtureRoutes/Moving/" + fixture_name) as Node3D
	_begin_sampling(fixture)
	await _ticks(12)
	runner.chibi_input.set_touch_move(Vector2.UP)
	await _ticks(12)
	if not _check(await _mount_with_input(Vector2.UP, true, 46),
			"%s catches from the checkpoint using movement and Jump" % fixture_name):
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
		var blocker := course.get_node("FixtureRoutes/Moving/CourseMovingGripBlocker")
		var hit := KinematicCollision3D.new()
		var blocked := runner.test_move(runner.global_transform, Vector3.RIGHT * 0.10, hit)
		var hit_body := hit.get_collider() as Node if blocked else null
		_check(hit_body != null and (hit_body == blocker or blocker.is_ancestor_of(hit_body)),
			"The real course blocker intercepts the capsule at the release point")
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
	for key: String in _samples:
		var stat: Vector2 = _samples[key]
		if key.ends_with("limb=0") or key.ends_with("limb=1"):
			hand_count += int(stat.x)
		else:
			shoe_count += int(stat.x)
		worst = maxf(worst, stat.y)
		print("%s %s count=%d max=%.4f m" % [case_name, key, int(stat.x), stat.y])
	_check(hand_count >= min_samples and worst <= MAX_CONTACT_ERROR
		and (not require_shoe or shoe_count > 0),
		"%s stays within 3 cm on sampled loaded limbs (%d hands, %d shoes, %.4f m)"
		% [case_name, hand_count, shoe_count, worst])


func _launch_course() -> bool:
	change_scene_to_file(TITLE_SCENE)
	if not await _wait_scene(TITLE_SCENE):
		return false
	await _ticks(25)
	var title := current_scene
	_click(title.get_node("ArtworkCanvas/TitleControls/PlayButton") as Control)
	await _ticks(46)
	var atlas := title.get_node_or_null("AtlasPreview") as Control
	if atlas == null:
		return _check(false, "Title Play opens Atlas")
	var pin := atlas.get_node("DesignCanvas/MapViewport/WorldMap/NatureObstacleCoursePin") as Control
	_click(pin)
	await _ticks(30)
	if not _check(atlas.get("selected_destination_id") == &"nature_obstacle_course",
			"Atlas selects the Nature Obstacle Course"):
		return false
	_click(atlas.get_node("DesignCanvas/Postcard/LaunchButton") as Control)
	if not await _wait_scene(COURSE_SCENE):
		return false
	course = current_scene as Node3D
	return true


func _reset_to(id: StringName) -> bool:
	_release_inputs()
	for index in course.get_checkpoint_count():
		if course.get_checkpoint_id(index) == id:
			return course.restart_from_checkpoint(index)
	return _check(false, "Missing course checkpoint %s" % id)


func _sample_loaded_limbs() -> void:
	if not is_instance_valid(_sample_root) or not runner.is_wall_climbing():
		return
	var pose := runner.pose_mod
	var drawn_transform := _skeleton.get_global_transform_interpolated()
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
		var key := "%s limb=%d" % [runner._wall_climb.phase, limb]
		var stats: Vector2 = _samples.get(key, Vector2.ZERO)
		_samples[key] = Vector2(stats.x + 1.0, maxf(stats.y, error))


func _release_inputs() -> void:
	if is_instance_valid(runner):
		runner.chibi_input.set_touch_move(Vector2.ZERO)
		runner.chibi_input.set_touch_jump(false)


func _click(control: Control) -> void:
	var point := control.get_global_transform_with_canvas() * (control.size * 0.5)
	if OS.get_cmdline_user_args().has("--mobile-menu"):
		for pressed in [true, false]:
			var finger := InputEventScreenTouch.new()
			finger.index = 1
			finger.position = point
			finger.pressed = pressed
			root.push_input(finger, true)
		return
	for pressed in [true, false]:
		var mouse := InputEventMouseButton.new()
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.position = point
		mouse.global_position = point
		mouse.pressed = pressed
		mouse.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		root.push_input(mouse, true)


func _wait_scene(path: String) -> bool:
	var deadline := Time.get_ticks_msec() + 25_000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == path:
			return true
	return _check(false, "Scene opens through the normal menu: " + path)


func _ticks(count: int) -> void:
	for _tick in count:
		await physics_frame


func _check(result: bool, message: String) -> bool:
	print("PASS: " + message if result else "FAIL: " + message)
	if not result:
		_failures += 1
	return result
