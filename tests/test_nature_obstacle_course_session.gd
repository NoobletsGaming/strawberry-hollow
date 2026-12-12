extends SceneTree

## Visit-local reset, input, fixture, and carry checks for the normal course.
## Run with: godot --headless --path . --script res://tests/run_all.gd -- --filter nature_obstacle_course_session

const COURSE_SCENE := "res://levels/nature_obstacle_course/nature_obstacle_course.tscn"
const RUNNER_SCENE := "res://features/runner/chibi_runner.tscn"
const PEBBLE_ID: StringName = &"material.river_pebble"
const CARRY_CHECKPOINT_ID: StringName = &"carry_lane"
const WORLD_ROUTE_CHECKPOINT_ID: StringName = &"mixed_world_route"
const PauseJournalScript := preload("res://ui/menu/journal/pause_journal.gd")
const WORLD_CLOCK_SEED := "user://test_nature_course_scope/world_clock.json"

var _course: Node3D
var _runner: ParkourController
var _failures := 0
var _checks := 0
var _save_point_reasons: Array[StringName] = []
var _seeded_clock_bytes := PackedByteArray()
var _seeded_clock_minutes := 0.0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_seed_global_clock_save()
	var save_points := root.get_node_or_null("SaveHub")
	if save_points != null:
		save_points.moment.connect(_on_save_point)

	var packed := load(COURSE_SCENE) as PackedScene
	_check(packed != null, "The normal Nature Obstacle Course scene loads")
	if packed == null:
		await _finish(save_points)
		return

	_course = packed.instantiate() as Node3D
	root.add_child(_course)
	current_scene = _course
	_runner = _course.get_node_or_null("Runner") as ParkourController
	await _ticks(8)
	_check(_runner != null and _course.get_node_or_null("Checkpoints") != null,
		"The course owns a direct production Runner and ordered checkpoints")
	if _runner == null:
		await _finish(save_points)
		return

	_check(_course.get_checkpoint_count() >= 10
		and _course.get_checkpoint_id(0) == &"start"
		and _checkpoint_index(CARRY_CHECKPOINT_ID) >= 0
		and _checkpoint_index(WORLD_ROUTE_CHECKPOINT_ID) >= 0,
		"Stable start, environmental route, and carry-lane checkpoint IDs remain ordered")
	_check(_course.get_active_movement_profile() == &"adaptive"
		and _runner.adaptive_grounded_movement
		and _runner.anim_ctrl.is_adaptive_traversal_enabled()
		and not _course.is_in_group(&"world_time_level"),
		"A fresh course visit opts its shared runner and animation bindings into Adaptive without registering the global world clock")
	_check(is_instance_valid(_runner.wind_field)
		and _runner.wind_field.get_parent() == _course,
		"The runner receives this course's local wind provider explicitly")
	_check(is_instance_valid(_runner.touch_hud._course_pause_page)
		and _runner.touch_hud._course_pause_page.get_parent() == null,
		"The course's optional pause page remains visit-local before Journal opens")

	_test_capsule_isolation()
	await _test_fall_reset()
	await _test_hanging_reset()
	await _test_swim_reset()
	await _test_deterministic_fixtures()
	await _test_environmental_route_contract()
	await _test_held_inputs_and_camera()
	await _test_carry_and_place_inputs()
	await _test_course_pause_page()

	_check(_save_point_reasons.is_empty(),
		"Course resets and carry placement do not request a global persistence save point")
	_check(_clock_save_is_unchanged(),
		"The seeded world-clock save and count are unchanged during the course visit")

	_course.queue_free()
	await process_frame
	await process_frame
	_course = (load(COURSE_SCENE) as PackedScene).instantiate() as Node3D
	root.add_child(_course)
	current_scene = _course
	_runner = _course.get_node("Runner") as ParkourController
	await _ticks(6)
	var detached_page: Control = _runner.touch_hud._course_pause_page
	_check(is_instance_valid(detached_page) and detached_page.get_parent() == null,
		"Before pause, the Course page is held detached by its visit's HUD")
	_course.queue_free()
	await process_frame
	await process_frame
	_check(not is_instance_valid(detached_page),
		"A visit that ends before pause frees its detached Course page with the HUD")
	_check(_save_point_reasons.is_empty() and _clock_save_is_unchanged(),
		"A fresh course visit leaves the seeded world save untouched as well")
	await _finish(save_points)


func _test_capsule_isolation() -> void:
	var authored_runner := (load(RUNNER_SCENE) as PackedScene).instantiate() as ParkourController
	var authored_capsule := authored_runner.collision_shape.shape as CapsuleShape3D
	var course_capsule := _runner.collision_shape.shape as CapsuleShape3D
	_check(authored_capsule != null and course_capsule != null and authored_capsule != course_capsule,
		"The course duplicates the runner capsule before slide state can mutate it")
	if authored_capsule != null and course_capsule != null:
		var authored_height := authored_capsule.height
		_runner.call("_set_capsule_slide", true)
		_check(is_equal_approx(course_capsule.height, _runner.config.slide_capsule_height)
			and is_equal_approx(authored_capsule.height, authored_height),
			"Sliding in the course cannot change the shared production capsule resource")
		_course.restart_from_checkpoint()
	authored_runner.free()


func _test_fall_reset() -> void:
	var start := _course.get_node("Checkpoints/Start") as Marker3D
	_runner.reset_for_respawn(start.global_position + Vector3.UP * 6.0)
	_runner.velocity = Vector3(2.0, -2.0, 0.0)
	var saw_fall := false
	for _frame in 16:
		await physics_frame
		saw_fall = saw_fall or _runner.was_falling or _runner.air_time > 0.0
		if saw_fall:
			break
	_check(saw_fall, "The fall-reset case enters ordinary airborne movement")
	_course.restart_from_checkpoint()
	_check(_runner.current_state == "Locomotion"
		and _runner.global_position.distance_to(start.global_position) < 0.03
		and _runner.velocity.length_squared() < 0.0001
		and is_zero_approx(_runner.air_time)
		and is_zero_approx(_runner.flow_level),
		"Reset from a fall returns the runner to the checkpoint with no fall momentum")

	# Also exercise the authored recovery volume's deferred, runner-only route.
	_runner.global_position = Vector3(0.0, -8.0, start.global_position.z)
	_runner.velocity = Vector3.ZERO
	for _frame in 8:
		await physics_frame
		if _runner.global_position.distance_to(start.global_position) < 0.03:
			break
	_check(_runner.global_position.distance_to(start.global_position) < 0.03,
		"Entering FallRecoveryVolume defers a runner-only return to the selected checkpoint")


func _test_hanging_reset() -> void:
	# Seed the runner's current hanging state and support link directly. The
	# parkour suite covers entering a real ledge hang; this case isolates the
	# course reset boundary.
	var support := StaticBody3D.new()
	_course.add_child(support)
	_runner.transition_to("LedgeHang")
	_runner.ledge_support = support
	_runner.ledge_edge_point = Vector3(1.0, 2.0, 3.0)
	_runner.ledge_wall_normal = Vector3.FORWARD
	_runner.velocity = Vector3.ZERO
	_check(_runner.current_state == "LedgeHang" and _runner.ledge_support == support,
		"The reset case starts in the production hanging state with its support link")
	_course.restart_from_checkpoint()
	_check(_runner.current_state == "Locomotion" and _runner.ledge_support == null
		and _runner.velocity.length_squared() < 0.0001,
		"Reset from a hang releases support and restores neutral movement")
	support.queue_free()
	await process_frame


func _test_swim_reset() -> void:
	var water := _course.get_node("FixtureRoutes/Water/CurrentWater") as WaterBody3D
	_runner.reset_for_respawn(Vector3(0.0, 0.1, -46.0))
	_runner.velocity = Vector3.ZERO
	var entered_water := false
	for _frame in 12:
		await physics_frame
		if _runner.current_state == "PoolSwim":
			entered_water = _runner.get_active_water() == water
			break
	_check(entered_water, "The swim-reset case enters the course's local current water")
	_course.restart_from_checkpoint()
	var start := _course.get_node("Checkpoints/Start") as Marker3D
	_check(_runner.current_state == "Locomotion" and _runner.get_active_water() == null
		and _runner.camera_ctrl.get_camera_water() == null
		and _runner.global_position.distance_to(start.global_position) < 0.03,
		"Reset from swimming clears water state and camera presentation")


func _test_deterministic_fixtures() -> void:
	var phase_fixtures: Array[Node] = []
	for node in get_nodes_in_group(&"nature_course_resettable"):
		if _course.is_ancestor_of(node) and node.has_method("fixture_phase_seconds"):
			phase_fixtures.append(node)
	_check(phase_fixtures.size() >= 2,
		"The course exposes moving and rotating fixtures through its local reset group")
	await _ticks(18)
	var moving := _course.get_node("FixtureRoutes/Moving/MovingPlatform")
	var rotating := _course.get_node("FixtureRoutes/Moving/RotatingGrip")
	var moving_phase_before := float(moving.call("fixture_phase_seconds"))
	var rotating_phase_before := float(rotating.call("fixture_phase_seconds"))
	_course.restart_from_checkpoint()
	var moving_phase_first := float(moving.call("fixture_phase_seconds"))
	var rotating_phase_first := float(rotating.call("fixture_phase_seconds"))
	await _ticks(18)
	_check(not is_equal_approx(moving_phase_before, moving_phase_first)
		and not is_equal_approx(rotating_phase_before, rotating_phase_first),
		"The moving platform and rotating grip advance during a run")
	_course.restart_from_checkpoint()
	_check(is_equal_approx(float(moving.call("fixture_phase_seconds")), moving_phase_first)
		and is_equal_approx(float(rotating.call("fixture_phase_seconds")), rotating_phase_first),
		"Repeated reset restores the moving and rotating fixture phases exactly")
	var swing := _course.get_node("FixtureRoutes/StationPractice/RopeSwing")
	swing.set("is_ridden", true)
	_course.restart_from_checkpoint()
	_check(not bool(swing.get("is_ridden")), "Reset returns the course rope swing to its rest state")


func _test_environmental_route_contract() -> void:
	var route_index := _checkpoint_index(WORLD_ROUTE_CHECKPOINT_ID)
	var route_checkpoint := _course.get_node("Checkpoints/MixedWorldRoute") as Marker3D
	var route_pad := _course.get_node("FixtureRoutes/Moving/WorldRouteApproachPad") as StaticBody3D
	_check(route_index >= 0 and route_checkpoint != null and route_pad != null
		and route_checkpoint.global_position.distance_to(route_pad.global_position) < 0.01,
		"The mixed world route starts from a matched, fixed checkpoint approach")
	if route_index >= 0:
		_course.restart_from_checkpoint(route_index)
		await _ticks(10)
		var route_xz := Vector2(_runner.global_position.x, _runner.global_position.z)
		var checkpoint_xz := Vector2(route_checkpoint.global_position.x, route_checkpoint.global_position.z)
		_check(_runner.is_on_floor() and route_xz.distance_to(checkpoint_xz) < 0.03,
			"Reset settles the mixed-route start on its fixed approach pad (on_floor=%s, offset=%.3f)"
			% [str(_runner.is_on_floor()), route_xz.distance_to(checkpoint_xz)])

	var moving := _course.get_node("FixtureRoutes/Moving/MovingPlatform") as AnimatableBody3D
	var fixed := _course.get_node("FixtureRoutes/Moving/FixedPlatform") as StaticBody3D
	var moving_shape := moving.get_node("CollisionShape3D").shape as BoxShape3D
	var fixed_shape := fixed.get_node("CollisionShape3D").shape as BoxShape3D
	moving.call("reset_fixture")
	var moving_at_start := moving.global_position
	var moving_phase_start := float(moving.call("fixture_phase_seconds"))
	await _ticks(90)
	_check(moving_at_start.distance_to(moving.global_position) > 0.9
		and not is_equal_approx(moving_phase_start, float(moving.call("fixture_phase_seconds"))),
		"The translating support moves under its authored course phase")
	moving.call("reset_fixture")
	await _ticks(1)
	_check(moving_shape != null and fixed_shape != null
		and moving_shape.size.is_equal_approx(fixed_shape.size)
		and moving.global_position.distance_to(Vector3(
			fixed.global_position.x, moving.global_position.y, fixed.global_position.z + 4.2
		)) < 0.02
		and moving.global_basis.x.distance_to(fixed.global_basis.x) < 0.02,
		"The fixed platform matches the translating platform at its reset pose (phase=%.3f, moving=%s fixed=%s)"
		% [float(moving.call("fixture_phase_seconds")), str(moving.global_position), str(fixed.global_position)])
	var rotating := _course.get_node("FixtureRoutes/Moving/RotatingGrip") as AnimatableBody3D
	var fixed_grip := _course.get_node(
		"FixtureRoutes/Moving/FixedRotatingGripCounterpart"
	) as StaticBody3D
	var rotating_shape := rotating.get_node("CollisionShape3D").shape as BoxShape3D
	var fixed_grip_shape := fixed_grip.get_node("CollisionShape3D").shape as BoxShape3D
	rotating.call("reset_fixture")
	await _ticks(1)
	var grip_basis_start := rotating.global_basis
	_check(rotating_shape != null and fixed_grip_shape != null
		and rotating_shape.size.is_equal_approx(fixed_grip_shape.size)
		and rotating.global_basis.x.distance_to(fixed_grip.global_basis.x) < 0.02,
		"The fixed handhold matches the rotating grip at its reset pose (phase=%.3f, basis=%s/%s)"
		% [float(rotating.call("fixture_phase_seconds")), str(rotating.global_basis), str(fixed_grip.global_basis)])
	await _ticks(60)
	_check(not grip_basis_start.is_equal_approx(rotating.global_basis),
		"The rotating grip changes its live support frame")
	rotating.call("reset_fixture")

	var wind := _course.get_node("WindField") as Node3D
	var wind_centre: Vector3 = wind.global_position
	var wind_at_centre: Vector3 = wind.call("flow_velocity_at", wind_centre)
	var wind_outside: Vector3 = wind.call("flow_velocity_at", wind_centre + Vector3(6.0, 0.0, 0.0))
	_check(_runner.wind_field == wind
		and wind_at_centre.distance_to(Vector3(2.4, 0.0, 0.0)) < 0.02
		and wind_outside.is_zero_approx(),
		"The mixed route samples its live bounded crosswind")

	var water := _course.get_node("FixtureRoutes/Water/CurrentWater") as WaterBody3D
	var current_at_centre: Vector3 = water.call("get_current_at", water.global_position)
	var current_outside: Vector3 = water.call(
		"get_current_at", water.global_position + Vector3(3.0, 0.0, 0.0)
	)
	_check(current_at_centre.distance_to(Vector3(0.0, 0.0, -1.1)) < 0.02
		and current_outside.is_zero_approx(),
		"The water route samples its live local current and edge boundary")

	var branch := _course.get_node("FittedWoodlandProps/OverheadBirchBranch") as Node3D
	var branch_collision := branch.get_node_or_null("GeneratedStockMeshCollision")
	var arch := _course.get_node("FittedWoodlandProps/ArrivalRootArch") as Node3D
	var arch_collision := arch.get_node_or_null("GeneratedStockMeshCollision")
	var branch_bodies: Array[Node] = []
	var arch_bodies: Array[Node] = []
	if branch_collision != null:
		branch_bodies = branch_collision.find_children("*", "StaticBody3D", true, false)
	if arch_collision != null:
		arch_bodies = arch_collision.find_children("*", "StaticBody3D", true, false)
	_check(branch_collision != null and not branch_bodies.is_empty()
		and arch_collision != null and not arch_bodies.is_empty()
		and not arch.is_in_group(&"climbable_wall"),
		"The branch and smooth arrival arch use visible-mesh collision, while the smooth underside stays untagged")

	var beam := _course.get_node("FixtureRoutes/StationPractice/BalanceBeam") as ParkourBalanceBeam
	var pole := _course.get_node("FixtureRoutes/StationPractice/PerchPole") as ParkourPole
	var rope := _course.get_node("FixtureRoutes/StationPractice/BalanceRope") as BalanceRope
	var swing := _course.get_node("FixtureRoutes/StationPractice/RopeSwing")
	_check(beam != null and pole != null and rope != null and swing != null
		and rope.post_paths.size() == 3,
		"The world route retains production beam, pole, rope, and swing transfer fixtures")

	var adaptive_reactions := _course.get_node_or_null("RunnerAutomaticReactions")
	_check(adaptive_reactions != null,
		"Adaptive course visits bind traversal-aware automatic reactions")
	_course.restart_from_checkpoint(route_index)
	if adaptive_reactions != null:
		_check(is_zero_approx(float(adaptive_reactions.get("_state_elapsed")))
			and is_zero_approx(float(adaptive_reactions.get("_context_elapsed"))),
			"Resetting the mixed route clears transient automatic-reaction timing")
	_course.restart_from_checkpoint(0)


func _test_held_inputs_and_camera() -> void:
	var input := _runner.chibi_input
	var start := _course.get_node("Checkpoints/Start") as Marker3D
	input.set_touch_move(Vector2.RIGHT)
	input.set_touch_jump(true)
	input.set_touch_slide(true)
	input.trigger_touch_pickup()
	input.add_touch_look(Vector2(32.0, -18.0))
	input._mouse_accum = Vector2(4.0, -3.0)
	_runner.camera_ctrl.apply_wheel_zoom(-1.0)
	Input.action_press(&"move_forward")
	Input.action_press(&"jump")
	Input.action_press(&"pick_up")
	_course.restart_from_checkpoint()
	_check(not _runner.touch_hud.is_gameplay_input_suppressed()
		and input._touch_move == Vector2.ZERO and input._touch_look_accum == Vector2.ZERO
		and input._mouse_accum == Vector2.ZERO and not input._touch_jump_held
		and not input._touch_slide_held and not input._touch_pickup_queued,
		"Reset clears active touch fingers, buffered actions, and stale view deltas")
	_check(input._ignore_gamepad_look_until_neutral
		and input._held_at_resume.has(&"jump") and input._held_at_resume.has(&"pick_up")
		and input._guarded_movement_actions.has(&"move_forward"),
		"Reset guards held keyboard actions and the gamepad look stick until neutral/release")
	_check(is_zero_approx(float(_runner.camera_ctrl.get("_zoom_amount")))
		and _runner.camera_ctrl.yaw == float(start.get_meta(&"camera_yaw", start.global_rotation.y))
		and _runner.camera_ctrl.pitch == float(start.get_meta(&"camera_pitch", -0.22)),
		"Checkpoint reset clears zoom and restores its authored camera view")
	await _ticks(2)
	_check(input.move_vec == Vector2.ZERO and not input.jump_held
		and not input.pickup_just_pressed and _runner.global_position.distance_to(start.global_position) < 0.03,
		"Held movement and actions do not resume until their input releases")
	Input.action_release(&"move_forward")
	Input.action_release(&"jump")
	Input.action_release(&"pick_up")
	await _ticks(2)
	_check(input.move_vec == Vector2.ZERO and not input.jump_held,
		"Releasing guarded actions returns input aggregation to neutral")


func _test_carry_and_place_inputs() -> void:
	for mode in [&"touch", &"keyboard", &"controller"]:
		_course.restart_from_checkpoint(_checkpoint_index(CARRY_CHECKPOINT_ID))
		var pickup := _course.get_node("FixtureRoutes/Carry/RiverPebblePickup") as Node3D
		var spot := _course.get_node("FixtureRoutes/Carry/PlacementSpot") as Area3D
		var controls := _course.get_node("CourseControls")
		_runner.global_position = pickup.global_position + Vector3.UP * 0.15
		await _ticks(2)
		var normally_reachable: bool = _runner.call("_nearest_pickup") == pickup
		_check(normally_reachable,
			"The ordinary production pickup query can reach the pebble for %s placement" % mode)
		if normally_reachable:
			_runner.chibi_input.trigger_touch_pickup()
			await physics_frame
		_check(_runner.inventory.get_quantity(PEBBLE_ID) == 1
			and bool(pickup.get("_taken")),
			"The normal touch pick-up action gives one local item for %s placement" % mode)
		var presenter := _runner.get_node_or_null("ChibiRigBinder/ChibiCarryPresenter")
		if mode == &"touch":
			_check(presenter != null and is_instance_valid(presenter.get("acknowledgement_root")),
				"The production carry presenter starts a transient pickup acknowledgement")
		_runner.global_position = spot.global_position
		await _ticks(2)
		var rejected_reason: String = spot.check_placement_at(spot.global_position + Vector3.RIGHT)
		_check(rejected_reason == "Keep the whole pebble on the marked stand"
			and spot.committed_placement_count() == 0
			and _runner.inventory.get_quantity(PEBBLE_ID) == 1,
			"Shared BuildLayout validation rejects an off-stand trial without committing or charging the carried pebble (reason='%s', commits=%d, item=%d)"
			% [rejected_reason, spot.committed_placement_count(), _runner.inventory.get_quantity(PEBBLE_ID)])
		_course.call("_refresh_controls")
		_check(_course.can_place_carried_item()
			and controls.place_touch_button.visible,
			"The marked stand exposes Place in context for %s" % mode)
		match mode:
			&"touch":
				controls.place_touch_button.pressed.emit()
			&"keyboard":
				var key := InputEventKey.new()
				key.keycode = KEY_F
				key.physical_keycode = KEY_F
				key.pressed = true
				controls.call("_input", key)
			&"controller":
				var button := InputEventJoypadButton.new()
				button.button_index = JOY_BUTTON_RIGHT_STICK
				button.pressed = true
				controls.call("_input", button)
		await process_frame
		var placed := spot.get_node("PlacedPebble") as Node3D
		_check(_runner.inventory.get_quantity(PEBBLE_ID) == 0 and placed.visible
			and spot.committed_placement_count() == 1,
			"The %s Place action validates and commits one visit-local pebble placement" % mode)
		_course.restart_from_checkpoint(_checkpoint_index(CARRY_CHECKPOINT_ID))
		_check(_runner.inventory.get_quantity(PEBBLE_ID) == 0
			and not placed.visible and bool(pickup.get("visible"))
			and int(pickup.get("quantity")) == 1
			and spot.committed_placement_count() == 0,
			"Reset after %s placement clears its in-memory layout, carry, and dry fixtures" % mode)
		if mode == &"touch":
			var carry_pose: ChibiCarryPoseModifier
			if presenter != null:
				carry_pose = presenter.get("carry_pose_modifier") as ChibiCarryPoseModifier
			_check(presenter != null and presenter.get("acknowledgement_root") == null
				and presenter.get("_hand_targets_world").is_empty()
				and is_zero_approx(float(presenter.get("_pose_weight")))
				and carry_pose != null and is_zero_approx(carry_pose.pose_weight)
				and not carry_pose.pose_enabled,
				"Course reset clears only transient carry pose and acknowledgement history")


func _test_course_pause_page() -> void:
	var hud := _runner.touch_hud
	var page := hud._course_pause_page
	var controls := _course.get_node("CourseControls")
	hud.set_menu_open(true)
	await process_frame
	var journal := hud._journal
	_check(journal != null and journal._active_page == PauseJournalScript.Page.COURSE
		and page.is_visible_in_tree(),
		"Opening pause shows the visit-local Course page by default")
	var tab := journal._course_tab as Button if journal != null else null
	var previous := controls.previous_checkpoint_button as Button
	var next := controls.next_checkpoint_button as Button
	var reset := controls.reset_button as Button
	var return_button := controls.return_to_atlas_button as Button
	_check(tab != null and previous.focus_neighbor_bottom == previous.get_path_to(next)
		and next.focus_neighbor_bottom == next.get_path_to(reset)
		and reset.focus_neighbor_bottom == reset.get_path_to(return_button)
		and return_button.focus_neighbor_bottom == return_button.get_path_to(journal._resume_button),
		"Controller focus moves through checkpoint, reset, return, and Resume controls")
	_check(controls.previous_checkpoint_button.is_visible_in_tree()
		and controls.reset_button.is_visible_in_tree()
		and controls.return_to_atlas_button.is_visible_in_tree()
		and journal._resume_button.is_visible_in_tree(),
		"Checkpoint, reset, return, and Resume controls share the visible Course page")
	var original_page := page
	var original_tab := tab
	var replacement_page := Control.new()
	hud.bind_course_pause_page(replacement_page)
	await process_frame
	_check(not is_instance_valid(original_page) and journal._course_overlay == replacement_page
		and journal._course_tab == original_tab and journal._tab_buttons.count(original_tab) == 1,
		"Replacing Course page content reuses its single journal tab and frees old content")
	hud.set_menu_open(false)
	await process_frame


func _seed_global_clock_save() -> void:
	var clock := root.get_node_or_null("WorldClock")
	if clock == null:
		_check(false, "The WorldClock autoload is available for the persistence comparison")
		return
	var directory := ProjectSettings.globalize_path("user://test_nature_course_scope")
	DirAccess.make_dir_recursive_absolute(directory)
	clock.set("save_path", WORLD_CLOCK_SEED)
	clock.set("running", false)
	clock.set("world_minutes", 4321.5)
	clock.set("moon_phase", 0.125)
	clock.set("_saved_state", {})
	_check(bool(clock.call("save")), "The test seeds an isolated world-clock save")
	_seeded_clock_bytes = FileAccess.get_file_as_bytes(WORLD_CLOCK_SEED)
	_seeded_clock_minutes = float(clock.get("world_minutes"))


func _clock_save_is_unchanged() -> bool:
	var clock := root.get_node_or_null("WorldClock")
	return (
		clock != null and not _seeded_clock_bytes.is_empty()
		and FileAccess.get_file_as_bytes(WORLD_CLOCK_SEED) == _seeded_clock_bytes
		and is_equal_approx(float(clock.get("world_minutes")), _seeded_clock_minutes)
	)


func _on_save_point(reason: StringName) -> void:
	_save_point_reasons.append(reason)


func _ticks(count: int) -> void:
	for _frame in count:
		await physics_frame


func _check(condition: bool, description: String) -> void:
	_checks += 1
	if condition:
		print("[PASS] ", description)
	else:
		_failures += 1
		printerr("[FAIL] ", description)


func _checkpoint_index(checkpoint_id: StringName) -> int:
	if not is_instance_valid(_course):
		return -1
	for index in _course.get_checkpoint_count():
		if _course.get_checkpoint_id(index) == checkpoint_id:
			return index
	return -1


func _finish(save_points: Node) -> void:
	if save_points != null and save_points.moment.is_connected(_on_save_point):
		save_points.moment.disconnect(_on_save_point)
	print("=== NATURE COURSE SESSION: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
