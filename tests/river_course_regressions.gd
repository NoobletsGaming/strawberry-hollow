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

	var player := level.get_node_or_null("Player") as ChibiPlayer
	var water := level.get_node_or_null("CreekWater") as WaterBody3D
	var placement: RiverPlacement3D
	if water != null and not water.river_placement_path.is_empty():
		placement = water.get_node_or_null(water.river_placement_path) as RiverPlacement3D
	if player == null or water == null or placement == null:
		check.call(false, "River fixture exposes ChibiRunner, CreekWater, and its configured river path")
		level.queue_free()
		await tree.process_frame
		return

	var adapter := ChibiWaterAdapter.new()
	level.add_child(adapter)
	adapter.bind(player.chibi, player.chibi.get_node("AnimationPresenter"), player,
		Callable(), player.chibi.get_node("TraversalController"))
	var query_methods_available := true
	for method_name in WATER_QUERY_METHODS:
		query_methods_available = query_methods_available and water.has_method(method_name)
	check.call(query_methods_available,
		"CreekWater exposes point-based surface, ceiling, depth, and current queries")
	if not query_methods_available:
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
		var found := WaterBody3D.find_at(player.chibi, Vector3(sample.x, surface_y - probe_depth, sample.z))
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
		and WaterBody3D.find_at(player.chibi, Vector3(upstream_reach_midpoint.x,
			upper_surface - upper_probe_depth, upstream_reach_midpoint.z)) == water \
		and water.contains_horizontal(downstream_reach_midpoint) and is_finite(lower_surface) \
		and lower_depth > 0.02 and lower_current.length() > 0.03 \
		and WaterBody3D.find_at(player.chibi, Vector3(downstream_reach_midpoint.x,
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
				and WaterBody3D.find_at(player.chibi, gap_sample) == null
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


	# Enter and cross the join with the same player and water adapter used in play.
	var join := section_points[creek_join_index]
	var before := section_points[creek_join_index - 1].lerp(join, 0.72)
	var after := join.lerp(section_points[creek_join_index + 1], 0.62)
	player.travel_to(Transform3D(Basis.IDENTITY, _spawn_at_safe_depth(level, water, before, START_SWIM_DEPTH)))
	player.orient_camera_to(Transform3D.IDENTITY)
	await _ticks(tree, 12)
	var swimming: bool = adapter.get_water_state().get("swimming", false) == true
	var start := player.chibi.global_position
	var stable: bool = swimming
	for _tick in 160:
		var delta := Vector2(after.x - player.chibi.global_position.x, after.z - player.chibi.global_position.z)
		player.set_touch_move(delta.normalized() if delta.length() > 0.25 else Vector2.ZERO)
		await _ticks(tree, 1)
		stable = stable and adapter.get_water_state().get("swimming", false) == true and adapter.get_active_water() == water
	player.set_touch_move(Vector2.ZERO)
	var travel := Vector2(player.chibi.global_position.x - start.x, player.chibi.global_position.z - start.z).length()
	check.call(stable and travel > 1.0, "An uninterrupted swim crosses CreekJoin on the same water volume (%.2f m)" % travel)
	var surface_start := player.chibi.global_position.y
	player.set_touch_actions(false, true)
	await _ticks(tree, 30)
	var dive_y := player.chibi.global_position.y
	player.set_touch_actions(true, false)
	await _ticks(tree, 60)
	player.set_touch_actions(false, false)
	check.call(dive_y < surface_start - 0.15 and player.chibi.global_position.y > dive_y + 0.15
		and adapter.get_active_water() == water, "The sloping river supports diving and rising")
	level.queue_free()
	await tree.process_frame

func _test_rooftop_flat_water_defaults(tree: SceneTree, check: Callable) -> void:
	var level := (load(ROOFTOP_GYM_SCENE) as PackedScene).instantiate() as Node3D
	tree.root.add_child(level)
	await _ticks(tree, 8)
	var pool := level.get_node_or_null("Zone5_SlopedSwimPool") as ChibiPool
	var player := level.get_node_or_null("Player") as ChibiPlayer
	var session := level.get_node_or_null("AdaptiveSession")
	var adapter := session.get("water_adapter") as ChibiWaterAdapter if session != null else null
	if pool == null or pool.water_body == null or player == null or adapter == null:
		check.call(false, "Rooftop Gym exposes its pool, player and water adapter")
		level.queue_free()
		return
	var water := pool.water_body
	var flat_defaults := true
	for local_sample in [Vector3(14.8, 0.0, 0.0), Vector3(16.2, 0.0, 0.0)]:
		var sample := water.to_global(local_sample)
		var surface := _surface_height(water, sample)
		var ceiling := float(water.call("get_volume_ceiling_height_at", sample))
		flat_defaults = flat_defaults and absf(surface - water.get_surface_height()) < 0.01 \
			and absf(ceiling - surface) < 0.01 and absf(_max_depth(water, sample) - water.max_depth) < 0.01 \
			and _current_at(water, sample).length() < 0.001
	check.call(flat_defaults, "Rooftop pool has a flat surface, fixed depth and zero current")
	player.travel_to(Transform3D(Basis.IDENTITY, water.to_global(Vector3(15.0, -1.55, 0.0))))
	await _ticks(tree, 12)
	var start := player.chibi.global_position
	await _ticks(tree, 60)
	var drift := Vector2(player.chibi.global_position.x - start.x, player.chibi.global_position.z - start.z).length()
	check.call(adapter.get_active_water() == water and adapter.get_water_state().get("swimming", false) == true
		and drift < 0.10, "Rooftop swimmers enter the pool and remain still without current")
	player.set_touch_move(Vector2.UP)
	await _ticks(tree, 45)
	player.set_touch_move(Vector2.ZERO)
	check.call(player.chibi.global_position.distance_to(start) > 0.45 and adapter.get_active_water() == water,
		"Rooftop pool swimming responds to stick input")
	level.queue_free()
	await tree.process_frame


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


func _ticks(tree: SceneTree, count: int) -> void:
	for _tick in count:
		await tree.physics_frame
		await tree.process_frame
