extends RefCounted

## Focused continuous-river, swimming, and walkout checks using a test fixture.
## Movement is driven through ChibiInput's touch-stick methods. Explicit spawns
## keep the flow and steering measurements repeatable without a full trail run.

const RIVER_FIXTURE := "res://tests/fixtures/river_course_fixture.tscn"
const ROOFTOP_GYM_SCENE := "res://levels/rooftop_gym/rooftop_parkour_gym.tscn"
const WATER_QUERY_METHODS: Array[StringName] = [
	&"get_surface_height_at",
	&"get_volume_ceiling_height_at",
	&"get_max_depth_at",
	&"get_current_at",
]
const DOWNSTREAM_LANDMARKS := [
	"CreekJoin",
	"UpperReach",
	"ChannelBend",
	"LowerReach",
	"ApproachToExit",
	"DownstreamExit",
]
const UPSTREAM_LANDMARKS := [
	"NorthwestInlet",
	"BroadBend",
]
const OUTLET_LANDMARKS := [
	"OutletReach01",
	"OutletReach02",
	"OutletReach03",
	"OutletReach04",
	"OutletReach05",
	"OutletReach06",
	"WaterfallLip",
	"WaterfallLanding",
	"OutletLowerTransition",
	"OutletReach07",
	"OutletTaper",
	"SoutheastOutlet",
]
const APPROVED_WATERFALL_LIP := Vector3(48.0, 0.28, -52.125)
const APPROVED_WATERFALL_LANDING := Vector3(48.8, -0.98, -52.575)
const APPROVED_WATERFALL_WIDTH_SCALE := 0.91
const START_SWIM_DEPTH := 0.78


func run(tree: SceneTree, check: Callable) -> void:
	Engine.physics_ticks_per_second = 60
	await _test_river_course(tree, check)
	await _test_rooftop_flat_water_defaults(tree, check)


func _test_river_course(tree: SceneTree, check: Callable) -> void:
	var packed := load(RIVER_FIXTURE) as PackedScene
	if packed == null:
		check.call(false, "River course regression loads its test fixture")
		return
	var level := packed.instantiate() as Node3D
	tree.root.add_child(level)
	await _ticks(tree, 8)

	var player := level.get_node_or_null("ChibiRunner") as ParkourController
	var water := level.get_node_or_null("CreekWater") as WaterBody3D
	var placement: RiverPlacement3D
	if water != null and not water.river_placement_path.is_empty():
		placement = water.get_node_or_null(water.river_placement_path) as RiverPlacement3D
	if player == null or water == null or placement == null:
		check.call(false, "River fixture exposes ChibiRunner, CreekWater, and its configured river path")
		level.queue_free()
		await tree.process_frame
		return

	player.chibi_input.set_touch_mode(true)
	player.chibi_input.clear_touch_input()
	var query_methods_available := true
	for method_name in WATER_QUERY_METHODS:
		query_methods_available = query_methods_available and water.has_method(method_name)
	check.call(query_methods_available,
		"CreekWater exposes point-based surface, ceiling, depth, and current queries")
	if not query_methods_available:
		player.chibi_input.clear_touch_input()
		level.queue_free()
		await tree.process_frame
		return

	var sections: Array[RiverSection3D] = placement.get_sections()
	var section_points := placement.get_section_points()
	var section_names := PackedStringArray()
	for section in sections:
		section_names.append(String(section.name))
	var landmarks_in_order := true
	var previous_landmark_index := -1
	for landmark_name in UPSTREAM_LANDMARKS + DOWNSTREAM_LANDMARKS + OUTLET_LANDMARKS:
		var landmark_index := section_names.find(landmark_name)
		landmarks_in_order = landmarks_in_order and landmark_index > previous_landmark_index
		previous_landmark_index = landmark_index
	var has_authored_reach := sections.size() >= UPSTREAM_LANDMARKS.size() \
		+ DOWNSTREAM_LANDMARKS.size() + OUTLET_LANDMARKS.size() \
		and section_points.size() == sections.size() and landmarks_in_order
	var creek_join_index := section_names.find("CreekJoin")
	var northwest_inlet_index := section_names.find("NorthwestInlet")
	var broad_bend_index := section_names.find("BroadBend")
	var southeast_outlet_index := section_names.find("SoutheastOutlet")
	if has_authored_reach:
		var inlet := section_points[northwest_inlet_index]
		var creek_join := section_points[creek_join_index]
		has_authored_reach = northwest_inlet_index == 0 and broad_bend_index < creek_join_index \
			and inlet.x < creek_join.x - 3.0 and inlet.distance_to(creek_join) > 10.0 \
			and southeast_outlet_index == sections.size() - 1
	check.call(has_authored_reach,
		"The inlet, original downstream route, and waterfall outlet landmarks stay in authored order")
	if not has_authored_reach:
		player.chibi_input.clear_touch_input()
		level.queue_free()
		await tree.process_frame
		return

	var waterfalls: Array[RiverWaterfall3D] = []
	for child in placement.get_children():
		if child is RiverWaterfall3D:
			waterfalls.append(child as RiverWaterfall3D)
	var outlet_waterfall: RiverWaterfall3D = waterfalls[0] if waterfalls.size() == 1 else null
	var waterfall_lip: RiverSection3D = outlet_waterfall.get_upstream_section() if outlet_waterfall != null else null
	var waterfall_landing: RiverSection3D = outlet_waterfall.get_downstream_section() if outlet_waterfall != null else null
	var waterfall_lip_index := placement.get_section_index(waterfall_lip) if waterfall_lip != null else -1
	var waterfall_landing_index := placement.get_section_index(waterfall_landing) if waterfall_landing != null else -1
	var has_one_valid_outlet_waterfall := waterfalls.size() == 1 \
		and outlet_waterfall != null and outlet_waterfall.name == "OutletWaterfall" \
		and outlet_waterfall.get_parent() == placement and outlet_waterfall.is_valid_drop() \
		and waterfall_lip != null and waterfall_landing != null \
		and waterfall_lip.name == "WaterfallLip" and waterfall_landing.name == "WaterfallLanding" \
		and waterfall_lip_index >= 0 and waterfall_landing_index == waterfall_lip_index + 1
	check.call(has_one_valid_outlet_waterfall,
		"The southeast outlet has one valid waterfall between its adjacent saved lip and landing stations")
	if not has_one_valid_outlet_waterfall:
		player.chibi_input.clear_touch_input()
		level.queue_free()
		await tree.process_frame
		return

	var waterfall_drop := waterfall_lip.global_position.y - waterfall_landing.global_position.y
	var waterfall_span := Vector2(waterfall_landing.global_position.x - waterfall_lip.global_position.x,
		waterfall_landing.global_position.z - waterfall_lip.global_position.z).length()
	var approved_location_and_scale := waterfall_lip.global_position.distance_to(APPROVED_WATERFALL_LIP) < 0.05 \
		and waterfall_landing.global_position.distance_to(APPROVED_WATERFALL_LANDING) < 0.05 \
		and absf(waterfall_drop - 1.26) < 0.03 and absf(waterfall_span - 0.92) < 0.03 \
		and absf(outlet_waterfall.width_scale - APPROVED_WATERFALL_WIDTH_SCALE) < 0.01
	check.call(approved_location_and_scale,
		"The southeast fall keeps the approved 1.26 m drop, 0.92 m span, and 0.91 width scale (%.2f m, %.2f m, %.2f)"
		% [waterfall_drop, waterfall_span, outlet_waterfall.width_scale])

	var river_surface := water.get_node_or_null("RiverSurface") as MeshInstance3D
	var flat_surface := water.get_node_or_null("Surface") as MeshInstance3D
	var river_only := bool(water.get("river_only"))
	var no_flat_mesh := flat_surface == null or not flat_surface.visible or flat_surface.mesh == null
	check.call(river_only and no_flat_mesh and river_surface != null and river_surface.visible \
		and river_surface.mesh != null and river_surface.mesh.get_surface_count() > 0,
		"The shared river uses one river-only surface without a flat water mesh")

	var coverage_samples: Array[Vector3] = []
	for index in section_points.size():
		if index == waterfall_lip_index or index == waterfall_landing_index:
			continue
		coverage_samples.append(section_points[index])
	for index in range(section_points.size() - 1):
		if index == waterfall_lip_index:
			continue
		coverage_samples.append(section_points[index].lerp(section_points[index + 1], 0.5))
	var continuous_surface := true
	var same_water_body := water.is_in_group(WaterBody3D.WATER_GROUP)
	var surface_failures := PackedStringArray()
	var body_failures := PackedStringArray()
	for sample in coverage_samples:
		var surface_y := _surface_height(water, sample)
		var depth := _max_depth(water, sample)
		var inside_surface := water.contains_horizontal(sample)
		var valid_depth := depth > 0.02
		continuous_surface = continuous_surface and inside_surface and is_finite(surface_y) and valid_depth
		if not inside_surface or not is_finite(surface_y) or not valid_depth:
			surface_failures.append("%s inside=%s y=%.3f depth=%.3f" % [str(sample), str(inside_surface), surface_y, depth])
			same_water_body = false
			continue
		var probe_depth := minf(0.10, depth * 0.5)
		var found := WaterBody3D.find_at(player, Vector3(sample.x, surface_y - probe_depth, sample.z))
		same_water_body = same_water_body and found == water
		if found != water:
			var found_name := "none" if found == null else String(found.name)
			body_failures.append("%s selected=%s" % [str(sample), found_name])
	check.call(continuous_surface,
		"Both reaches keep a finite, nonzero-depth surface at every ordinary station and segment midpoint (%d samples; %s)"
		% [coverage_samples.size(), "; ".join(surface_failures)])
	check.call(same_water_body,
		"Every ordinary segment before and after the drop resolves through the same CreekWater volume (%s)"
		% "; ".join(body_failures))

	var upstream_reach_midpoint := section_points[waterfall_lip_index - 1].lerp(
		section_points[waterfall_lip_index], 0.5)
	var downstream_reach_midpoint := section_points[waterfall_landing_index].lerp(
		section_points[waterfall_landing_index + 1], 0.5)
	var upper_surface := _surface_height(water, upstream_reach_midpoint)
	var lower_surface := _surface_height(water, downstream_reach_midpoint)
	var upper_depth := _max_depth(water, upstream_reach_midpoint)
	var lower_depth := _max_depth(water, downstream_reach_midpoint)
	var upper_current := _current_at(water, upstream_reach_midpoint)
	var lower_current := _current_at(water, downstream_reach_midpoint)
	var upper_probe_depth := minf(0.10, upper_depth * 0.5)
	var lower_probe_depth := minf(0.10, lower_depth * 0.5)
	var both_reaches_have_water := water.contains_horizontal(upstream_reach_midpoint) \
		and is_finite(upper_surface) and upper_depth > 0.02 and upper_current.length() > 0.03 \
		and WaterBody3D.find_at(player, Vector3(upstream_reach_midpoint.x,
			upper_surface - upper_probe_depth, upstream_reach_midpoint.z)) == water \
		and water.contains_horizontal(downstream_reach_midpoint) and is_finite(lower_surface) \
		and lower_depth > 0.02 and lower_current.length() > 0.03 \
		and WaterBody3D.find_at(player, Vector3(downstream_reach_midpoint.x,
			lower_surface - lower_probe_depth, downstream_reach_midpoint.z)) == water
	check.call(both_reaches_have_water,
		"The upper and lower outlet reaches keep their own surface, swim volume, and downstream current")

	var gap_footprint_valid := true
	var gap_has_no_water_volume := true
	for along_fraction in [0.2, 0.5, 0.8]:
		var centerline := waterfall_lip.global_position.lerp(waterfall_landing.global_position, along_fraction)
		for height_fraction in [0.0, 0.25, 0.5, 0.75, 1.0]:
			var gap_sample := Vector3(centerline.x,
				lerpf(waterfall_lip.global_position.y, waterfall_landing.global_position.y, height_fraction),
				centerline.z)
			var inside_gap := outlet_waterfall.contains_projected_gap_xz(gap_sample)
			gap_footprint_valid = gap_footprint_valid and inside_gap
			var query_surface := _surface_height(water, gap_sample)
			gap_has_no_water_volume = gap_has_no_water_volume and inside_gap \
				and not water.contains_horizontal(gap_sample) and is_nan(query_surface) \
				and is_nan(float(water.call("get_volume_ceiling_height_at", gap_sample))) \
				and _max_depth(water, gap_sample) == 0.0 \
				and _current_at(water, gap_sample).is_zero_approx() \
				and WaterBody3D.find_at(player, gap_sample) == null
	check.call(gap_footprint_valid and gap_has_no_water_volume,
		"The one southeast waterfall gap has no runtime surface, swim volume, depth, or current at five heights across its face")

	var downhill_surface_values: Array[float] = []
	for index in section_points.size():
		if index == waterfall_lip_index or index == waterfall_landing_index:
			downhill_surface_values.append(section_points[index].y)
		else:
			downhill_surface_values.append(_surface_height(water, section_points[index]))
	var downhill_surface := downhill_surface_values.size() == section_points.size()
	for index in range(1, downhill_surface_values.size()):
		downhill_surface = downhill_surface and is_finite(downhill_surface_values[index - 1]) \
			and is_finite(downhill_surface_values[index]) \
			and downhill_surface_values[index] <= downhill_surface_values[index - 1] + 0.05
	var total_drop: float = downhill_surface_values.front() - downhill_surface_values.back() \
		if not downhill_surface_values.is_empty() else 0.0
	check.call(downhill_surface and total_drop > 0.25,
		"The runtime waterline descends from its northwest inlet through the fall to the southeast outlet (%.2f m total drop)" % total_drop)

	var slow_index := broad_bend_index
	var fast_reach_end := section_names.find("ApproachToExit")
	var fast_index := _section_index_by_speed(sections, creek_join_index + 1, fast_reach_end, true)
	var flow_sample := section_points[fast_index]
	var flow_current := _current_at(water, flow_sample)
	var flow_tangent_2d := _section_tangent(section_points, fast_index)
	var flow_tangent := Vector3(flow_tangent_2d.x, 0.0, flow_tangent_2d.y)
	var current_alignment := Vector2(flow_current.x, flow_current.z).normalized().dot(flow_tangent_2d)
	check.call(flow_current.is_finite() and flow_current.length() > 0.2 and current_alignment > 0.75,
		"The river current points downstream along the authored channel (speed %.2f m/s, alignment %.2f)"
		% [flow_current.length(), current_alignment])
	check.call(_max_depth(water, flow_sample) >= 1.0,
		"The fast river reach has enough queried depth to enter the swim state (%.2f m)"
		% _max_depth(water, flow_sample))
	var slow_current := _current_at(water, section_points[slow_index])
	check.call(_max_depth(water, section_points[slow_index]) >= 1.0,
		"The slow bend remains deep enough for continuous swimming (%.2f m)"
		% _max_depth(water, section_points[slow_index]))
	check.call(slow_index != fast_index and slow_current.length() > 0.03 \
		and flow_current.length() > slow_current.length() + 0.15,
		"The broad bend has a slower positive current than the downhill reach (%.2f to %.2f m/s)"
		% [slow_current.length(), flow_current.length()])
	await _exercise_river_camera_state(tree, level, player, water,
		section_points[creek_join_index], section_points[section_names.find("DownstreamExit")], check)

	# Swim across CreekJoin with ordinary stick input. The location is now one
	# landmark within a continuous river, so both sides should retain its flow.
	var join_before := section_points[creek_join_index - 1]
	var join := section_points[creek_join_index]
	var join_after := section_points[mini(creek_join_index + 1, section_points.size() - 1)]
	var join_start := join_before.lerp(join, 0.72)
	var join_target := join.lerp(join_after, 0.62)
	var join_spawn := _spawn_at_safe_depth(level, water, join_start, START_SWIM_DEPTH)
	var join_current_before_swim := _current_at(water, join_start)
	var join_entered := await _spawn_swimmer(tree, player, water, join_spawn)
	var join_start_xz := Vector2(player.global_position.x, player.global_position.z)
	var join_stable := join_entered and join_current_before_swim.length() > 0.03
	if join_entered:
		for _tick in 160:
			var target_delta := Vector2(join_target.x - player.global_position.x,
				join_target.z - player.global_position.z)
			if target_delta.length() > 0.25:
				player.chibi_input.set_touch_move(_stick_for_world_direction(player,
					Vector3(target_delta.x, 0.0, target_delta.y)))
			else:
				player.chibi_input.set_touch_move(Vector2.ZERO)
			await _ticks(tree, 1)
			join_stable = join_stable and player.current_state == "PoolSwim" and player.get_active_water() == water
	player.chibi_input.set_touch_move(Vector2.ZERO)
	var join_travel := Vector2(player.global_position.x, player.global_position.z).distance_to(join_start_xz)
	var join_current_after_swim := _current_at(water, player.global_position)
	check.call(join_stable and join_travel > 1.0 and join_current_after_swim.length() > 0.03,
		"One uninterrupted stick swim crosses CreekJoin without changing water body or losing current (%.2f m, %.2f to %.2f m/s)"
		% [join_travel, join_current_before_swim.length(), join_current_after_swim.length()])

	# Neutral inputs at both reaches show that the bend still flows, while the
	# faster downstream section carries a swimmer farther in the same time.
	var slow_drift: Dictionary = await _measure_neutral_drift(tree, level, player, water,
		section_points[slow_index], _section_tangent(section_points, slow_index))
	var fast_drift: Dictionary = await _measure_neutral_drift(tree, level, player, water,
		section_points[fast_index], flow_tangent_2d)
	check.call(bool(slow_drift.get("entered", false)) and bool(fast_drift.get("entered", false)) \
		and float(slow_drift.get("downstream", 0.0)) > 0.08 \
		and float(fast_drift.get("downstream", 0.0)) > float(slow_drift.get("downstream", 0.0)) + 0.12,
		"A neutral swimmer drifts through the slow bend and farther through the downhill reach (%.2f to %.2f m)"
		% [float(slow_drift.get("downstream", 0.0)), float(fast_drift.get("downstream", 0.0))])

	# Aim opposite the measured tangent so this check remains valid if the river
	# path is adjusted later without changing its direction.
	var upstream := -flow_tangent
	var upstream_spawn := _spawn_at_depth(water, flow_sample, START_SWIM_DEPTH)
	var upstream_entered := await _spawn_swimmer(tree, player, water, upstream_spawn)
	var upstream_origin := player.global_position
	if upstream_entered:
		for _tick in 120:
			player.chibi_input.set_touch_move(_stick_for_world_direction(player, upstream))
			await _ticks(tree, 1)
	var upstream_delta := Vector2(player.global_position.x - upstream_origin.x,
		player.global_position.z - upstream_origin.z)
	var upstream_progress := upstream_delta.dot(flow_tangent_2d)
	check.call(upstream_entered and player.current_state == "PoolSwim" and player.get_active_water() == water
		and upstream_progress < -0.30,
		"Touch-stick swimming makes upstream progress against the current (%.2f m)" % upstream_progress)

	# Dive and rise in the sloping reach, measuring against the local surface.
	var vertical_spawn := _spawn_at_depth(water, flow_sample, START_SWIM_DEPTH)
	var vertical_entered := await _spawn_swimmer(tree, player, water, vertical_spawn)
	if vertical_entered:
		player.chibi_input.set_touch_jump(true)
		await _ticks(tree, 35)
		player.chibi_input.set_touch_jump(false)
		await _ticks(tree, 5)
	var center_before_dive := player.get_capsule_center().y
	var dive_depth := 0.0
	var still_in_river_after_dive := false
	if vertical_entered:
		player.chibi_input.set_touch_slide(true)
		await _ticks(tree, 30)
		player.chibi_input.set_touch_slide(false)
		await _ticks(tree, 3)
		dive_depth = center_before_dive - player.get_capsule_center().y
		still_in_river_after_dive = player.current_state == "PoolSwim" and player.get_active_water() == water
		player.chibi_input.set_touch_jump(true)
		await _ticks(tree, 90)
		player.chibi_input.set_touch_jump(false)
		await _ticks(tree, 5)
	var center_after_rise := player.get_capsule_center().y
	var surface_under_player := _surface_height(water, player.global_position)
	var surface_blend := 0.0
	if player.anim_ctrl.anim_tree != null:
		surface_blend = float(player.anim_ctrl.anim_tree.get("parameters/Swim/SurfaceBlend/blend_amount"))
	check.call(still_in_river_after_dive and dive_depth > 0.30,
		"The dive control submerges Chibi in the sloping reach (%.2f m)" % dive_depth)
	check.call(player.current_state == "PoolSwim" and player.get_active_water() == water
		and absf(center_after_rise - surface_under_player) < 0.30 and surface_blend > 0.45,
		"The rise control returns Chibi to the local river surface (center %.2f, surface %.2f, blend %.2f)"
		% [center_after_rise, surface_under_player, surface_blend])

	# A cross-stream input should carry the swimmer to a real bank, then return
	# normal locomotion with its full dry speed cap.
	var bank_index := fast_index
	var bank_center := section_points[bank_index]
	var banks := placement.get_bank_positions(bank_index)
	var can_measure_bank := banks.size() == 2
	var exited_bank := false
	var exit_side := "none"
	if can_measure_bank:
		for side_index in 2:
			var lateral_bank: Vector3 = banks[side_index]
			var cross_direction := Vector3(lateral_bank.x - bank_center.x, 0.0,
				lateral_bank.z - bank_center.z).normalized()
			var bank_spawn := _spawn_at_depth(water, bank_center, START_SWIM_DEPTH)
			var bank_swimmer_ready := await _spawn_swimmer(tree, player, water, bank_spawn)
			if bank_swimmer_ready:
				for _tick in 240:
					player.chibi_input.set_touch_move(_stick_for_world_direction(player, cross_direction))
					await _ticks(tree, 1)
					if player.current_state == "Locomotion" and player.get_active_water() == null:
						exited_bank = true
						exit_side = "left" if side_index == 0 else "right"
						break
			player.chibi_input.set_touch_move(Vector2.ZERO)
			if exited_bank:
				break
	player.chibi_input.set_touch_move(Vector2.ZERO)
	await _ticks(tree, 24)
	check.call(can_measure_bank and exited_bank and player.current_state == "Locomotion"
		and player.get_active_water() == null and player.external_walk_speed_cap >= player.config.base_run_speed - 0.01
		and player.is_on_floor(),
		"Cross-stream stick input exits onto the %s bank and restores dry grounded movement" % exit_side)

	player.chibi_input.clear_touch_input()
	level.queue_free()
	await _ticks(tree, 2)


func _test_rooftop_flat_water_defaults(tree: SceneTree, check: Callable) -> void:
	var packed := load(ROOFTOP_GYM_SCENE) as PackedScene
	if packed == null:
		check.call(false, "Rooftop water regression loads the gym scene")
		return
	var level := packed.instantiate() as Node3D
	level.set("legacy_gym", true)
	tree.root.add_child(level)
	await _ticks(tree, 8)
	var pool := level.get_node_or_null("Zone5_SlopedSwimPool") as ChibiPool
	var player := level.get_node_or_null("ChibiRunner") as ParkourController
	if pool == null or pool.water_body == null or player == null:
		check.call(false, "Rooftop Gym exposes its ChibiPool water and runner")
		level.queue_free()
		await tree.process_frame
		return

	var water := pool.water_body
	var local_samples: Array[Vector3] = [Vector3(14.8, 0.0, 0.0), Vector3(16.2, 0.0, 0.0)]
	var flat_defaults := true
	for local_sample in local_samples:
		var sample := water.to_global(local_sample)
		var surface := _surface_height(water, sample)
		var ceiling := float(water.call("get_volume_ceiling_height_at", sample))
		var depth := _max_depth(water, sample)
		var current := _current_at(water, sample)
		flat_defaults = flat_defaults and absf(surface - water.get_surface_height()) < 0.01 \
			and absf(ceiling - surface) < 0.01 and absf(depth - water.max_depth) < 0.01 \
			and current.length() < 0.001
	check.call(flat_defaults,
		"Rooftop pool spatial queries preserve the flat surface, fixed depth, open ceiling, and zero current")

	var start := water.to_global(Vector3(15.0, -1.55, 0.0))
	player.chibi_input.set_touch_mode(true)
	player.chibi_input.clear_touch_input()
	player.camera_ctrl.yaw = 0.0
	var rooftop_swimmer_ready := await _spawn_swimmer(tree, player, water, start)
	var found_pool := WaterBody3D.find_at(player,
		Vector3(player.global_position.x, _surface_height(water, player.global_position) - 0.55,
			player.global_position.z)) == water
	var idle_start := player.global_position
	if rooftop_swimmer_ready:
		await _ticks(tree, 60)
	var idle_drift := Vector2(player.global_position.x - idle_start.x,
		player.global_position.z - idle_start.z).length()
	check.call(rooftop_swimmer_ready and found_pool and player.current_state == "PoolSwim" and player.get_active_water() == water
		and idle_drift < 0.10,
		"Rooftop swimmers still enter the correct pool and stay still without a current (%.2f m)" % idle_drift)

	var swim_start := player.global_position
	if rooftop_swimmer_ready:
		for _tick in 45:
			player.chibi_input.set_touch_move(_stick_for_world_direction(player, Vector3(0.0, 0.0, -1.0)))
			await _ticks(tree, 1)
	player.chibi_input.set_touch_move(Vector2.ZERO)
	var controlled_distance := Vector2(player.global_position.x - swim_start.x,
		player.global_position.z - swim_start.z).length()
	check.call(controlled_distance > 0.45 and player.current_state == "PoolSwim"
		and player.get_active_water() == water,
		"Rooftop flat-water swimming remains responsive to the existing stick input (%.2f m)" % controlled_distance)

	player.chibi_input.clear_touch_input()
	level.queue_free()
	await _ticks(tree, 2)


func _spawn_swimmer(tree: SceneTree, player: ParkourController, water: WaterBody3D,
		spawn_position: Vector3) -> bool:
	player.chibi_input.clear_touch_input()
	player.reset_for_respawn(spawn_position)
	player.camera_ctrl.yaw = 0.0
	await _ticks(tree, 10)
	return player.current_state == "PoolSwim" and player.get_active_water() == water


func _exercise_river_camera_state(tree: SceneTree, level: Node3D, player: ParkourController,
		water: WaterBody3D, upstream: Vector3, downstream: Vector3, check: Callable) -> void:
	var probe := Camera3D.new()
	probe.name = "RiverCameraWaterProbe"
	level.add_child(probe)
	var gameplay_camera := player.camera_ctrl.active_camera as Camera3D
	probe.make_current()
	player.camera_ctrl.active_camera = probe
	var shared_y := (_surface_height(water, upstream) + _surface_height(water, downstream)) * 0.5
	probe.global_position = Vector3(upstream.x, shared_y, upstream.z)
	probe.reset_physics_interpolation()
	await _ticks(tree, 30)
	var upstream_water := player.camera_ctrl.get_camera_water()
	var upstream_weight := float(player.camera_ctrl.get("_camera_water_weight"))

	probe.global_position = Vector3(downstream.x, shared_y, downstream.z)
	probe.reset_physics_interpolation()
	await _ticks(tree, 30)
	var downstream_water := player.camera_ctrl.get_camera_water()
	var downstream_weight := float(player.camera_ctrl.get("_camera_water_weight"))
	var follows_sloping_surface := upstream_water == water and downstream_water == water \
		and upstream_weight > 0.50 and downstream_weight < 0.35 \
		and upstream_weight > downstream_weight + 0.20
	check.call(follows_sloping_surface,
		"The active camera changes from underwater to mostly dry at the lower downstream surface at the same Y (%.2f; %.2f to %.2f blend)"
		% [shared_y, upstream_weight, downstream_weight])

	if is_instance_valid(gameplay_camera) and gameplay_camera.is_inside_tree():
		player.camera_ctrl.active_camera = gameplay_camera
		gameplay_camera.make_current()
	probe.queue_free()
	await _ticks(tree, 3)


func _spawn_at_depth(water: WaterBody3D, point: Vector3, depth: float) -> Vector3:
	return Vector3(point.x, _surface_height(water, point) - depth, point.z)


func _spawn_at_safe_depth(level: Node3D, water: WaterBody3D, point: Vector3, depth: float) -> Vector3:
	var spawn := _spawn_at_depth(water, point, depth)
	var terrain := level.get_node_or_null("CreekTerrain") as Node3D
	var terrain_data: Object = terrain.get("data") if terrain != null else null
	if terrain_data != null and terrain_data.has_method("get_surface_height"):
		var terrain_height := float(terrain_data.call("get_surface_height", point))
		if not is_nan(terrain_height) and not is_inf(terrain_height) and absf(terrain_height) < 1.0e20:
			spawn.y = maxf(spawn.y, terrain_height + 0.08)
	return spawn


func _surface_height(water: WaterBody3D, point: Vector3) -> float:
	return float(water.call("get_surface_height_at", point))


func _max_depth(water: WaterBody3D, point: Vector3) -> float:
	return float(water.call("get_max_depth_at", point))


func _current_at(water: WaterBody3D, point: Vector3) -> Vector3:
	var current: Vector3 = water.call("get_current_at", point)
	return current


func _section_index_by_speed(sections: Array[RiverSection3D], start_index: int,
		end_index: int, fastest: bool) -> int:
	var selected_index := clampi(start_index, 0, sections.size() - 1)
	var selected_speed := sections[selected_index].speed
	for index in range(selected_index + 1, mini(end_index, sections.size() - 1) + 1):
		var speed := sections[index].speed
		if (fastest and speed > selected_speed) or (not fastest and speed < selected_speed):
			selected_index = index
			selected_speed = speed
	return selected_index


func _section_tangent(points: PackedVector3Array, index: int) -> Vector2:
	var before := points[maxi(index - 1, 0)]
	var after := points[mini(index + 1, points.size() - 1)]
	var tangent := Vector2(after.x - before.x, after.z - before.z)
	if tangent.length_squared() < 0.0001 and index < points.size() - 1:
		var next := points[index + 1]
		tangent = Vector2(next.x - points[index].x, next.z - points[index].z)
	return tangent.normalized()


func _measure_neutral_drift(tree: SceneTree, level: Node3D, player: ParkourController,
		water: WaterBody3D, center: Vector3, tangent: Vector2) -> Dictionary:
	var safe_depth := minf(START_SWIM_DEPTH, _max_depth(water, center) * 0.65)
	var spawn := _spawn_at_safe_depth(level, water, center, safe_depth)
	var entered := await _spawn_swimmer(tree, player, water, spawn)
	var origin := player.global_position
	player.chibi_input.set_touch_move(Vector2.ZERO)
	if entered:
		await _ticks(tree, 120)
	var drift := Vector2(player.global_position.x - origin.x,
		player.global_position.z - origin.z)
	return {
		"entered": entered and player.current_state == "PoolSwim" and player.get_active_water() == water,
		"downstream": drift.dot(tangent),
		"lateral": absf(drift.dot(Vector2(-tangent.y, tangent.x))),
	}


func _stick_for_world_direction(player: ParkourController, direction: Vector3) -> Vector2:
	var wish := Vector3(direction.x, 0.0, direction.z).normalized()
	var camera_forward: Vector3 = player.camera_ctrl.get_forward_xz()
	var camera_right: Vector3 = player.camera_ctrl.get_right_xz()
	return Vector2(wish.dot(camera_right), -wish.dot(camera_forward)).limit_length(1.0)


func _ticks(tree: SceneTree, count: int) -> void:
	for _i in count:
		await tree.physics_frame
		await tree.process_frame
