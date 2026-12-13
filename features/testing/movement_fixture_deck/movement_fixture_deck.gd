@tool
class_name MovementFixtureDeck
extends Node3D

## Reusable, measured character movement fixtures with safe starts and repeatable supports.

const PALETTE := preload("res://features/stations/station_palette.gd")
const FixtureBoxScript := preload("res://features/testing/movement_fixture_deck/scripts/fixture_box.gd")
const MovingGripScript := preload("res://features/testing/movement_fixture_deck/scripts/moving_rotating_grip.gd")
const MOVING_PLATFORM_SCENE := preload("res://features/stations/moving_platform/translating_platform.tscn")
const ROTATING_GRIP_SCENE := preload("res://features/stations/rotating_grip/rotating_grip.tscn")

const ROUTE_STARTS := {
	&"flat_reference": "FlatReference",
	&"grade_30_dual_plant": "Grade30DualPlant",
	&"overhang_50": "Overhang50",
	&"overhang_90": "Overhang90",
	&"overhang_130": "Overhang130",
	&"cross_slope_vault": "CrossSlopeVault",
	&"smooth_span": "SmoothSpanUnderside",
	&"smooth_crown": "SmoothCrownUnderside",
	&"irregular_roots": "IrregularRoots",
	&"stepped_rock_west": "SteppedRockWest",
	&"stepped_rock_east": "SteppedRockEast",
	&"branch_underside": "BranchUnderside",
	&"outside_seam": "OutsideSeam",
	&"inside_seam": "InsideSeam",
	&"moving_grip": "MovingGrip",
	&"fixed_grip": "FixedGrip",
	&"moving_platform": "MovingPlatform",
	&"fixed_platform": "FixedPlatform",
}

var _built := false
var _mat_deck: StandardMaterial3D
var _mat_lane: StandardMaterial3D
var _mat_porcelain: StandardMaterial3D
var _mat_mint: StandardMaterial3D
var _mat_coral: StandardMaterial3D
var _mat_lavender: StandardMaterial3D
var _mat_peach: StandardMaterial3D
var _mat_support: StandardMaterial3D
var _mat_dark: StandardMaterial3D
var _routes: Node3D
var _starts: Node3D


func _ready() -> void:
	build_fixtures()


## Creates this deck's measured geometry and resettable supports once.
func build_fixtures() -> void:
	if _built:
		return
	_built = true
	_build_materials()
	_routes = Node3D.new()
	_routes.name = "FixtureRoutes"
	add_child(_routes)
	_starts = Node3D.new()
	_starts.name = "RouteStarts"
	add_child(_starts)
	_build_bay_markings()
	_build_flat_steps_and_grades()
	_build_overhang_and_roots()
	_build_branch_and_corner_routes()
	_build_gap_lanes()
	_build_moving_supports()
	_build_labels()
	_build_route_starts()
	reset_dynamic_fixtures()


## Returns the stable in-scene marker used to begin a named trial.
func get_route_start(route_id: StringName) -> Marker3D:
	var marker_name := str(ROUTE_STARTS.get(route_id, ""))
	if marker_name.is_empty():
		return null
	return get_node_or_null(NodePath("RouteStarts/" + marker_name)) as Marker3D


## Restores every moving support to its authored comparison phase.
func reset_dynamic_fixtures() -> void:
	_reset_fixture_tree(self)


func _reset_fixture_tree(parent: Node) -> void:
	for child in parent.get_children():
		if child.has_method(&"reset_fixture"):
			child.call(&"reset_fixture")
		_reset_fixture_tree(child)


func _build_materials() -> void:
	_mat_deck = _make_material(Color("e6ddd5"), 0.82)
	_mat_lane = _make_material(Color("eee4dc"), 0.86)
	_mat_porcelain = _make_material(PALETTE.PORCELAIN, 0.78)
	_mat_mint = _make_material(PALETTE.MINT, 0.74)
	_mat_coral = _make_material(PALETTE.CORAL, 0.74)
	_mat_lavender = _make_material(PALETTE.LAVENDER, 0.76)
	_mat_peach = _make_material(PALETTE.PEACH, 0.76)
	_mat_support = _make_material(Color("b2b8b5"), 0.82)
	_mat_dark = _make_material(Color("454b4d"), 0.84)


func _make_material(color: Color, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	return material


func _build_bay_markings() -> void:
	var markings := Node3D.new()
	markings.name = "BayMarkings"
	add_child(markings)
	# This open walk lane connects the bay to the regular Gym deck.
	_add_visual_strip(markings, "EntryRunner", Vector3(3.5, 0.012, 23.0), Vector3(7.0, 0.018, 2.0), _mat_lane)
	_add_visual_strip(markings, "EntryCenterline", Vector3(3.5, 0.024, 23.0), Vector3(6.8, 0.012, 0.09), _mat_mint)
	_add_visual_strip(markings, "BayNorthRule", Vector3(9.0, 0.014, 24.75), Vector3(17.6, 0.018, 0.09), _mat_support)
	_add_visual_strip(markings, "BaySouthRule", Vector3(9.0, 0.014, 0.25), Vector3(17.6, 0.018, 0.09), _mat_support)
	_add_visual_strip(markings, "BayWestRule", Vector3(0.25, 0.014, 12.5), Vector3(0.09, 0.018, 24.4), _mat_support)
	_add_visual_strip(markings, "BayEastRule", Vector3(17.75, 0.014, 12.5), Vector3(0.09, 0.018, 24.4), _mat_support)
	_add_visual_strip(markings, "TestLaneNorth", Vector3(3.0, 0.025, 18.55), Vector3(3.8, 0.012, 0.07), _mat_coral)
	_add_visual_strip(markings, "TestLaneGrades", Vector3(10.1, 0.025, 20.0), Vector3(10.1, 0.012, 0.07), _mat_lavender)
	_add_visual_strip(markings, "TestLaneRoots", Vector3(10.0, 0.025, 9.1), Vector3(10.0, 0.012, 0.07), _mat_peach)
	_add_visual_strip(markings, "TestLaneDynamic", Vector3(9.1, 0.025, 4.7), Vector3(16.0, 0.012, 0.07), _mat_mint)


func _build_flat_steps_and_grades() -> void:
	var steps := Node3D.new()
	steps.name = "StepsAndGrades"
	_routes.add_child(steps)
	_add_box(steps, "FlatReferencePad", Vector3(3.0, 0.1, 21.5), Vector3(4.0, 0.2, 3.2), _mat_lane, _mat_mint, 0.018)
	_add_box(steps, "StepsBase", Vector3(3.0, 0.1, 16.55), Vector3(2.2, 0.2, 1.0), _mat_porcelain, _mat_lavender, 0.025)
	_add_box(steps, "Step020", Vector3(3.0, 0.1, 15.2), Vector3(1.4, 0.2, 0.45), _mat_porcelain, _mat_mint, 0.025)
	_add_box(steps, "Step035", Vector3(3.0, 0.175, 14.2), Vector3(1.4, 0.35, 0.45), _mat_porcelain, _mat_coral, 0.025)
	_add_box(steps, "Step040", Vector3(3.0, 0.2, 13.2), Vector3(1.4, 0.4, 0.45), _mat_porcelain, _mat_coral, 0.025)
	_add_box(steps, "StepLanding", Vector3(3.0, 0.1, 12.1), Vector3(2.0, 0.2, 0.9), _mat_lane, _mat_mint, 0.025)

	var grades := Node3D.new()
	grades.name = "GradeLanes"
	steps.add_child(grades)
	var lanes: Array[Dictionary] = [
		{"name": "Grade15", "x": 6.0, "degrees": 15.0, "center_y": 0.366775, "landing_y": 0.683549},
		{"name": "Grade30", "x": 8.3, "degrees": 30.0, "center_y": 0.601962, "landing_y": 1.15392},
		{"name": "Grade45", "x": 10.6, "degrees": 45.0, "center_y": 0.799533, "landing_y": 1.54907},
		{"name": "Grade50", "x": 12.9, "degrees": 50.0, "center_y": 0.854611, "landing_y": 1.65922},
	]
	for lane: Dictionary in lanes:
		var lane_x := float(lane["x"])
		var lane_name := str(lane["name"])
		var ramp := _add_box(grades, lane_name, Vector3(lane_x, float(lane["center_y"]), 20.0),
			Vector3(1.3, 0.12, 2.0), _mat_porcelain, _mat_lavender, 0.025)
		ramp.rotation_degrees.x = float(lane["degrees"])
		_add_box(grades, lane_name + "Approach", Vector3(lane_x, 0.1, 21.6),
			Vector3(1.3, 0.2, 1.0), _mat_lane, _mat_mint, 0.02)
		_add_box(grades, lane_name + "HighLanding", Vector3(lane_x, float(lane["landing_y"]), 18.7),
			Vector3(1.3, 0.2, 0.5), _mat_lane, _mat_mint, 0.02)
		_add_visual_strip(grades, lane_name + "AngleStripe", Vector3(lane_x, float(lane["center_y"]) + 0.07, 20.0),
			Vector3(1.1, 0.012, 0.06), _mat_coral)


func _build_overhang_and_roots() -> void:
	var overhang := Node3D.new()
	overhang.name = "OverhangTests"
	_routes.add_child(overhang)
	_add_overhang_lane(overhang, "50", 1.6, 0.50)
	_add_overhang_lane(overhang, "90", 3.9, 0.90)
	_add_overhang_lane(overhang, "130", 6.2, 1.30)

	var vaults := Node3D.new()
	vaults.name = "VaultTests"
	_routes.add_child(vaults)
	_add_box(vaults, "Vault050SideSlope", Vector3(0.9, 0.45, 16.5), Vector3(1.4, 0.5, 0.5), _mat_support, _mat_coral, 0.035)
	_add_box(vaults, "VaultApproachSideSlope", Vector3(0.9, 0.1, 17.35), Vector3(1.6, 0.2, 1.2), _mat_lane, _mat_mint, 0.02)
	var sloped_landing := _add_box(vaults, "VaultSideSlopeLanding", Vector3(0.9, 0.1, 15.5), Vector3(1.6, 0.2, 1.4), _mat_lane, _mat_lavender, 0.02)
	sloped_landing.rotation_degrees.z = 9.0

	var root_route := Node3D.new()
	root_route.name = "IrregularRootCrossings"
	root_route.position = Vector3(10.0, 0.0, 9.5)
	_routes.add_child(root_route)
	_add_box(overhang, "RootApproachPad", Vector3(10.0, 0.1, 11.7), Vector3(4.2, 0.2, 1.0), _mat_lane, _mat_peach, 0.02)
	_add_root_ridge(root_route, "LowRootA", Vector3(-1.5, 0.18, 0.0), 0.15, 3.0, 0.12)
	_add_root_ridge(root_route, "LowRootB", Vector3(0.0, 0.22, -0.45), 0.19, 3.5, -0.12)
	_add_root_ridge(root_route, "HighRootA", Vector3(1.25, 0.25, -0.8), 0.24, 2.5, 0.33)
	_add_root_ridge(root_route, "RootReturn", Vector3(-0.8, 0.18, -1.2), 0.17, 3.3, -0.38)
	_add_root_ridge(root_route, "CrossingIrregular", Vector3(0.0, 0.16, 0.45), 0.12, 2.2, 0.55)

	var rock := _build_faceted_rock()
	rock.position = Vector3(10.0, 0.0, 15.0)
	_routes.add_child(rock)
	_add_box(overhang, "RockApproachWest", Vector3(8.0, 0.1, 15.0), Vector3(1.2, 0.2, 2.4), _mat_lane, _mat_peach, 0.02)
	_add_box(overhang, "RockApproachEast", Vector3(12.0, 0.1, 15.0), Vector3(1.2, 0.2, 2.4), _mat_lane, _mat_mint, 0.02)


func _build_branch_and_corner_routes() -> void:
	var branch := Node3D.new()
	branch.name = "BranchGripAssembly"
	branch.position = Vector3(5.3, 0.0, 16.7)
	branch.add_to_group(&"climbable_wall")
	_routes.add_child(branch)
	_add_box(branch, "BranchGripFace", Vector3(0.0, 0.45, 0.0), Vector3(2.0, 0.9, 0.18), _mat_porcelain, _mat_mint, 0.025)
	_add_box(branch, "BranchGripLip", Vector3(0.0, 0.95, -0.08), Vector3(2.0, 0.16, 0.42), _mat_support, _mat_coral, 0.025)
	_add_box(branch, "BranchGripLanding", Vector3(0.0, 0.93, -0.95), Vector3(2.3, 0.2, 1.45), _mat_porcelain, _mat_mint, 0.025)
	_add_box(branch, "BranchUnderholdLower", Vector3(0.0, 1.42, 0.2), Vector3(1.8, 0.16, 0.16), _mat_support, _mat_coral, 0.025)
	_add_box(branch, "BranchUnderholdUpper", Vector3(0.0, 2.02, 0.2), Vector3(1.8, 0.16, 0.16), _mat_support, _mat_lavender, 0.025)
	_add_box(_routes, "BranchSideApproach", Vector3(5.7, 0.1, 18.45), Vector3(2.8, 0.2, 1.8), _mat_lane, _mat_mint, 0.025)
	_add_box(_routes, "BranchStep", Vector3(5.3, 0.3, 17.45), Vector3(1.4, 0.6, 0.55), _mat_porcelain, _mat_peach, 0.025)

	var seams := Node3D.new()
	seams.name = "SeamRoutes"
	_routes.add_child(seams)
	var outside := Node3D.new()
	outside.name = "OutsideWrap"
	outside.position = Vector3(1.5, 0.0, 5.5)
	seams.add_child(outside)
	_build_seam_wrap(outside, "Outside", false)
	var inside := Node3D.new()
	inside.name = "InsideWrap"
	inside.position = Vector3(5.6, 0.0, 5.5)
	seams.add_child(inside)
	_build_seam_wrap(inside, "Inside", true)
	_add_box(seams, "OutsideWrapApproach", outside.position + Vector3(0.25, 0.45, 0.68),
		Vector3(1.5, 0.9, 0.6), _mat_lane, _mat_mint, 0.02)
	_add_box(seams, "InsideWrapApproach", inside.position + Vector3(0.8, 0.45, 0.68),
		Vector3(2.4, 0.9, 0.6), _mat_lane, _mat_lavender, 0.02)

	var arch := Node3D.new()
	arch.name = "StoneArch"
	arch.position = Vector3(6.8, 0.0, 13.0)
	_routes.add_child(arch)
	_add_box(arch, "WestPier", Vector3(-1.45, 0.75, 0.0), Vector3(0.85, 1.5, 1.0), _mat_porcelain, _mat_coral, 0.03)
	_add_box(arch, "EastPier", Vector3(1.45, 0.75, 0.0), Vector3(0.85, 1.5, 1.0), _mat_porcelain, _mat_coral, 0.03)
	_add_box(arch, "WestCorbel", Vector3(-1.25, 1.48, 0.0), Vector3(0.95, 0.42, 0.85), _mat_support, _mat_mint, 0.025)
	_add_box(arch, "EastCorbel", Vector3(1.25, 1.48, 0.0), Vector3(0.95, 0.42, 0.85), _mat_support, _mat_mint, 0.025)
	_add_box(arch, "SmoothSpan", Vector3(0.0, 1.92, 0.0), Vector3(3.2, 0.46, 0.75), _mat_porcelain, _mat_lavender, 0.025)
	_add_box(arch, "WestGrip", Vector3(-1.45, 0.81, 0.47), Vector3(0.70, 0.18, 0.5), _mat_support, _mat_peach, 0.02)

	var arrival_arch := Node3D.new()
	arrival_arch.name = "ArrivalRootArch"
	arrival_arch.position = Vector3(7.3, 0.0, 14.2)
	_routes.add_child(arrival_arch)
	_add_box(arrival_arch, "WestPost", Vector3(-1.45, 0.85, 0.0), Vector3(0.7, 1.7, 0.75), _mat_support, _mat_mint, 0.03)
	_add_box(arrival_arch, "EastPost", Vector3(1.45, 0.85, 0.0), Vector3(0.7, 1.7, 0.75), _mat_support, _mat_mint, 0.03)
	_add_box(arrival_arch, "SmoothCrown", Vector3(0.0, 1.92, 0.0), Vector3(3.35, 0.34, 0.75), _mat_porcelain, _mat_coral, 0.025)


func _build_seam_wrap(parent: Node3D, prefix: String, inside: bool) -> void:
	var west_center := 0.54 if inside else -0.51
	var east_center := 1.66 if inside else 0.51
	var face_width := 1.12 if inside else 1.02
	_add_box(parent, prefix + "FrontFaceWest", Vector3(west_center, 0.72, 0.0), Vector3(face_width, 1.44, 0.2), _mat_porcelain, _mat_peach, 0.025)
	_add_box(parent, prefix + "FrontFaceEast", Vector3(east_center, 0.72, 0.0), Vector3(face_width, 1.44, 0.2), _mat_porcelain, _mat_peach, 0.025)
	_add_box(parent, prefix + "FrontCap", Vector3(west_center, 1.52, 0.0), Vector3(face_width, 0.16, 0.2), _mat_support, _mat_coral, 0.025)
	_add_box(parent, prefix + "FrontCapEast", Vector3(east_center, 1.52, 0.0), Vector3(face_width, 0.16, 0.2), _mat_support, _mat_coral, 0.025)
	var return_x := 0.1 if inside else 0.9
	var return_z := 1.15 if inside else -1.05
	var return_depth := 2.1 if inside else 1.9
	_add_box(parent, prefix + "ReturnPanel", Vector3(return_x, 0.72, return_z), Vector3(0.2, 1.44, return_depth), _mat_porcelain, _mat_peach, 0.025)
	_add_box(parent, prefix + "ReturnCap", Vector3(return_x, 1.52, return_z), Vector3(0.2, 0.16, return_depth), _mat_support, _mat_coral, 0.025)
	if inside:
		_add_box(parent, prefix + "FrontBraceWest", Vector3(0.6675, 1.17, 0.1175), Vector3(0.865, 0.06, 0.035), _mat_coral)
		_add_box(parent, prefix + "FrontBraceEast", Vector3(1.66, 1.17, 0.1175), Vector3(1.12, 0.06, 0.035), _mat_coral)
		_add_box(parent, prefix + "ReturnBrace", Vector3(0.2175, 1.17, 1.15), Vector3(0.035, 0.06, 2.1), _mat_coral)
	else:
		_add_box(parent, prefix + "FrontBraceWest", Vector3(-0.51, 1.17, 0.1175), Vector3(1.02, 0.06, 0.035), _mat_coral)
		_add_box(parent, prefix + "FrontBraceEast", Vector3(0.51, 1.17, 0.1175), Vector3(1.02, 0.06, 0.035), _mat_coral)
		_add_box(parent, prefix + "ReturnBraceEnd", Vector3(1.0375, 1.17, 0.0), Vector3(0.035, 0.06, 0.2), _mat_coral)
		_add_box(parent, prefix + "ReturnBrace", Vector3(1.0175, 1.17, -1.05), Vector3(0.035, 0.06, 1.9), _mat_coral)


func _build_gap_lanes() -> void:
	var gaps := Node3D.new()
	gaps.name = "GapTests"
	_routes.add_child(gaps)
	_add_gap_lane(gaps, "Gap025", 22.0, 0.25, _mat_mint)
	_add_gap_lane(gaps, "Gap060", 17.0, 0.60, _mat_coral)
	_add_gap_lane(gaps, "Gap100", 12.0, 1.00, _mat_lavender)


func _add_gap_lane(parent: Node3D, lane_name: String, lane_z: float, gap: float, accent: Material) -> void:
	var lane := Node3D.new()
	lane.name = lane_name
	parent.add_child(lane)
	_add_box(lane, lane_name + "Approach", Vector3(14.8, 0.3, lane_z), Vector3(1.0, 0.6, 1.4), _mat_lane, accent, 0.03)
	_add_box(lane, lane_name + "NearLip", Vector3(15.55, 0.3, lane_z), Vector3(0.5, 0.6, 1.4), _mat_porcelain, accent, 0.03)
	var far_center := 16.05 + gap
	_add_box(lane, lane_name + "FarLip", Vector3(far_center, 0.3, lane_z), Vector3(0.5, 0.6, 1.4), _mat_porcelain, accent, 0.03)
	_add_box(lane, lane_name + "Landing", Vector3(far_center + 0.65, 0.3, lane_z), Vector3(0.8, 0.6, 1.4), _mat_lane, accent, 0.03)
	_add_visual_strip(lane, lane_name + "ClearanceRule", Vector3(15.8 + gap * 0.5, 0.62, lane_z - 0.77),
		Vector3(1.0 + gap, 0.012, 0.06), _mat_dark)


func _build_moving_supports() -> void:
	var moving := Node3D.new()
	moving.name = "Moving"
	_routes.add_child(moving)
	var motion_material := _make_material(Color("899391"), 0.62)
	var grip_material := _make_material(Color("dba486"), 0.66)
	_add_box(moving, "FixedPlatform", Vector3(9.7, 0.65, 2.5),
		Vector3(2.0, 0.2, 1.8), _mat_support, _mat_mint, 0.025)
	var moving_platform := MOVING_PLATFORM_SCENE.instantiate() as Node3D
	moving_platform.name = "MovingPlatform"
	moving_platform.position = Vector3(8.5, 0.65, 6.7)
	moving_platform.set("platform_size", Vector3(2.0, 0.2, 1.8))
	moving_platform.set("travel_axis", Vector3.RIGHT)
	moving_platform.set("travel_distance", 2.4)
	moving_platform.set("cycle_seconds", 6.0)
	moving_platform.set("start_phase_seconds", 0.0)
	moving_platform.set("platform_material", motion_material)
	moving.add_child(moving_platform)
	_add_visual_strip(moving, "FixedPlatformApproach", Vector3(9.7, 0.012, 4.1), Vector3(2.2, 0.018, 0.8), _mat_lane)
	_add_visual_strip(moving, "MovingPlatformApproach", Vector3(9.7, 0.012, 8.3), Vector3(2.2, 0.018, 0.8), _mat_lane)

	var rotating := ROTATING_GRIP_SCENE.instantiate() as Node3D
	rotating.name = "RotatingGrip"
	rotating.position = Vector3(12.5, 1.45, 2.5)
	rotating.set("grip_length", 1.8)
	rotating.set("grip_thickness", 0.14)
	rotating.set("rotation_period_seconds", 8.0)
	rotating.set("start_phase_seconds", 0.0)
	rotating.set("grip_material", grip_material)
	moving.add_child(rotating)
	_add_box(moving, "FixedRotatingGripCounterpart", Vector3(12.5, 1.45, 6.7),
		Vector3(1.8, 0.14, 0.14), _mat_support, _mat_coral, 0.025)

	var moving_grip := MovingGripScript.new() as Node3D
	moving_grip.name = "CourseMovingGrip"
	moving_grip.position = Vector3(15.0, 1.45, 2.5)
	moving_grip.set("grip_length", 1.8)
	moving_grip.set("grip_thickness", 0.14)
	moving_grip.set("travel_axis", Vector3.RIGHT)
	moving_grip.set("travel_distance", 2.8)
	moving_grip.set("cycle_seconds", 6.0)
	moving_grip.set("start_phase_seconds", 0.0)
	moving_grip.set("rotation_amplitude_degrees", 18.0)
	moving_grip.set("grip_material", grip_material)
	moving.add_child(moving_grip)
	_add_box(moving, "CourseMovingGripBlocker", Vector3(16.4, 0.95, 3.25),
		Vector3(0.9, 1.9, 0.42), _mat_porcelain, _mat_coral, 0.03)
	_add_box(moving, "FixedCourseGripControl", Vector3(15.0, 1.45, 6.7),
		Vector3(1.8, 0.14, 0.14), _mat_support, _mat_mint, 0.025)
	_add_box(moving, "FixedCourseGripBlocker", Vector3(16.4, 0.95, 7.45),
		Vector3(0.9, 1.9, 0.42), _mat_porcelain, _mat_coral, 0.03)
	_add_box(moving, "MovingGripApproachPad", Vector3(15.0, 0.1, 4.2),
		Vector3(2.8, 0.2, 2.4), _mat_lane, _mat_mint, 0.02)
	_add_box(moving, "CourseFixedGripApproachPad", Vector3(15.0, 0.1, 8.4),
		Vector3(2.4, 0.2, 2.4), _mat_lane, _mat_lavender, 0.02)


func _build_faceted_rock() -> StaticBody3D:
	var rock := StaticBody3D.new()
	rock.name = "CreekBankBoulder"
	rock.collision_layer = 1
	rock.collision_mask = 1
	var vertices := PackedVector3Array([
		Vector3(-1.35, 0.08, -1.1), Vector3(-0.72, 0.06, -1.55), Vector3(0.55, 0.07, -1.48), Vector3(1.35, 0.08, -0.9),
		Vector3(1.5, 0.07, 0.0), Vector3(1.16, 0.06, 1.08), Vector3(0.18, 0.07, 1.42), Vector3(-1.1, 0.06, 1.12),
		Vector3(-0.92, 0.56, -0.54), Vector3(-0.25, 0.9, -0.72), Vector3(0.75, 0.72, -0.48),
		Vector3(0.94, 0.55, 0.38), Vector3(0.22, 1.02, 0.65), Vector3(-0.75, 0.66, 0.53),
		Vector3(0.05, 0.86, 0.0),
	])
	var indices := PackedInt32Array([
		0, 1, 8, 1, 9, 8, 1, 2, 9, 2, 10, 9, 2, 3, 10, 3, 4, 10,
		4, 11, 10, 4, 5, 11, 5, 12, 11, 5, 6, 12, 6, 13, 12, 6, 7, 13,
		7, 8, 13, 7, 0, 8,
		8, 9, 14, 9, 10, 14, 10, 11, 14, 11, 12, 14, 12, 13, 14, 13, 8, 14,
	])
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for vertex_index: int in indices:
		surface.add_vertex(vertices[vertex_index])
	surface.generate_normals()
	var mesh := surface.commit()
	mesh.surface_set_material(0, _mat_porcelain)
	var visual := MeshInstance3D.new()
	visual.name = "FacetedGymShell"
	visual.mesh = mesh
	rock.add_child(visual)
	var collision := CollisionShape3D.new()
	collision.name = "CollisionShape3D"
	collision.shape = mesh.create_trimesh_shape()
	rock.add_child(collision)
	var accent := _add_visual_strip(rock, "CrestStripe", Vector3.ZERO, Vector3(0.42, 0.018, 0.06), _mat_coral)
	var ridge_a := vertices[11]
	var ridge_b := vertices[14]
	var ridge_c := vertices[12]
	var ridge_axis := (ridge_c - ridge_a).normalized()
	var ridge_normal := (ridge_b - ridge_a).cross(ridge_c - ridge_a).normalized()
	if ridge_normal.y < 0.0:
		ridge_normal = -ridge_normal
	var ridge_side := ridge_axis.cross(ridge_normal).normalized()
	accent.transform = Transform3D(
		Basis(ridge_axis, ridge_normal, ridge_side).orthonormalized(),
		(ridge_a + ridge_b + ridge_c) / 3.0 + ridge_normal * 0.010
	)
	return rock


func _add_root_ridge(parent: Node3D, ridge_name: String, pos: Vector3, radius: float, length: float, roll: float) -> void:
	var body := StaticBody3D.new()
	body.name = ridge_name
	body.position = pos
	body.rotation.z = roll
	body.collision_layer = 1
	body.collision_mask = 1
	var collision := CollisionShape3D.new()
	collision.name = "CollisionShape3D"
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = length
	collision.shape = shape
	collision.rotation.z = PI * 0.5
	body.add_child(collision)
	var visual := MeshInstance3D.new()
	visual.name = "Body"
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = radius
	cylinder.bottom_radius = radius
	cylinder.height = length
	cylinder.radial_segments = 20
	visual.mesh = cylinder
	visual.material_override = _mat_support
	visual.rotation.z = PI * 0.5
	body.add_child(visual)
	var stripe := MeshInstance3D.new()
	stripe.name = "CalibrationBand"
	var band := CylinderMesh.new()
	band.top_radius = radius + 0.008
	band.bottom_radius = radius + 0.008
	band.height = 0.05
	band.radial_segments = 20
	stripe.mesh = band
	stripe.material_override = _mat_coral if pos.x >= 0.0 else _mat_mint
	stripe.rotation.z = PI * 0.5
	stripe.position.x = -length * 0.18
	body.add_child(stripe)
	parent.add_child(body)


func _build_labels() -> void:
	_add_label("MOVEMENT LAB", Vector3(9.0, 3.25, 24.2), 48, _mat_porcelain.albedo_color)
	_add_label("FLAT / STEP LIMIT", Vector3(3.0, 2.2, 19.3), 24, PALETTE.CORAL)
	_add_label("15°  ·  30°  ·  45°  ·  50°", Vector3(10.0, 2.5, 22.1), 22, PALETTE.LAVENDER)
	_add_label("0.50 M", Vector3(1.6, 2.0, 9.7), 18, PALETTE.MINT)
	_add_label("0.90 M", Vector3(3.9, 2.0, 9.7), 18, PALETTE.LAVENDER)
	_add_label("1.30 M", Vector3(6.2, 2.0, 9.7), 18, PALETTE.CORAL)
	_add_label("IRREGULAR FOOTING", Vector3(10.0, 2.0, 11.6), 18, PALETTE.MINT)
	_add_label("HANDS / CORNERS", Vector3(6.8, 2.7, 13.0), 20, PALETTE.LAVENDER)
	_add_label("CROSS-SLOPE VAULT", Vector3(0.9, 2.0, 19.3), 18, PALETTE.CORAL)
	_add_label("MOVING  ↔  FIXED", Vector3(11.0, 3.1, 4.2), 22, PALETTE.MINT)
	_add_label("GAP MEASURES", Vector3(16.0, 1.45, 23.0), 18, PALETTE.CORAL)


func _add_label(text_value: String, at: Vector3, font_size_value: int, color: Color) -> void:
	var label := Label3D.new()
	label.name = text_value.to_pascal_case().replace(" ", "")
	label.text = text_value
	label.position = at
	label.font_size = font_size_value
	label.pixel_size = 0.004
	label.modulate = color
	label.outline_size = 8
	label.outline_modulate = Color("30383b")
	label.no_depth_test = false
	add_child(label)


func _build_route_starts() -> void:
	_add_marker("FlatReference", Vector3(3.0, 0.2, 22.75))
	_add_marker("Grade30DualPlant", Vector3(8.3, 0.78, 20.0))
	_add_marker("Overhang50", Vector3(1.6, 0.2, 13.5))
	_add_marker("Overhang90", Vector3(3.9, 0.2, 13.5))
	_add_marker("Overhang130", Vector3(6.2, 0.2, 13.5))
	_add_marker("CrossSlopeVault", Vector3(0.9, 0.2, 18.0))
	_add_marker("SmoothSpanUnderside", Vector3(6.8, 0.1, 14.2))
	_add_marker("SmoothCrownUnderside", Vector3(7.3, 0.1, 15.5))
	_add_marker("IrregularRoots", Vector3(9.4, 0.03, 10.8))
	_add_marker("SteppedRockWest", Vector3(9.55, 1.18, 15.4))
	_add_marker("SteppedRockEast", Vector3(10.45, 1.18, 15.4))
	_add_marker("BranchUnderside", Vector3(5.3, 0.1, 18.3))
	_add_marker("OutsideSeam", Vector3(1.1, 0.96, 6.18))
	_add_marker("InsideSeam", Vector3(6.4, 0.96, 6.18))
	_add_marker("MovingGrip", Vector3(15.0, 0.1, 4.3))
	_add_marker("FixedGrip", Vector3(15.0, 0.1, 8.5))
	_add_marker("MovingPlatform", Vector3(9.7, 0.75, 6.7))
	_add_marker("FixedPlatform", Vector3(9.7, 0.75, 2.5))
	_add_marker("Gap025", Vector3(14.8, 0.6, 22.0))
	_add_marker("Gap060", Vector3(14.8, 0.6, 17.0))
	_add_marker("Gap100", Vector3(14.8, 0.6, 12.0))


func _add_marker(marker_name: String, marker_position: Vector3) -> Marker3D:
	var marker := Marker3D.new()
	marker.name = marker_name
	marker.position = marker_position
	_starts.add_child(marker)
	return marker


func _add_overhang_lane(parent: Node, suffix: String, center_x: float, clearance: float) -> void:
	var center := Vector3(center_x, 0.1, 9.6)
	_add_box(parent, "OverhangApproach" + suffix, Vector3(center_x, 0.1, 11.5), Vector3(2.6, 0.2, 1.0), _mat_lane, _mat_mint, 0.025)
	_add_box(parent, "OverhangFloor" + suffix, center, Vector3(1.8, 0.2, 2.8), _mat_porcelain, _mat_lavender, 0.025)
	_add_box(parent, "OverhangRoof" + suffix, Vector3(center_x, 0.28 + clearance, 9.6), Vector3(1.8, 0.16, 2.8), _mat_support, _mat_coral, 0.025)
	_add_box(parent, "OverhangExit" + suffix, Vector3(center_x, 0.1, 7.7), Vector3(2.6, 0.2, 1.0), _mat_lane, _mat_mint, 0.025)


func _add_box(
	parent: Node, box_name: String, box_position: Vector3, box_size: Vector3, body_material: Material,
	trim_material: Material = null, trim_thickness: float = 0.0, trim_axis: int = Vector3.AXIS_Y
) -> StaticBody3D:
	var body := FixtureBoxScript.new() as StaticBody3D
	body.name = box_name
	body.position = box_position
	body.set("fixture_size", box_size)
	body.set("fixture_material", body_material)
	body.set("cap_material", trim_material)
	body.set("cap_thickness", trim_thickness)
	body.set("cap_axis", trim_axis)
	parent.add_child(body)
	return body


func _add_visual_strip(parent: Node, strip_name: String, at: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var strip := MeshInstance3D.new()
	strip.name = strip_name
	strip.position = at
	var mesh := BoxMesh.new()
	mesh.size = size
	strip.mesh = mesh
	strip.material_override = material
	strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(strip)
	return strip
