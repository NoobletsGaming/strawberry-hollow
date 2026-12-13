extends SceneTree

## Checks the Gym-owned reusable geometry and deterministic fixture reset API.

const LAB_HELPERS := preload("res://tests/movement_lab_test_helpers.gd")
const REQUIRED_STARTS := [
	"FlatReference", "Grade30DualPlant", "Overhang50", "Overhang90", "Overhang130",
	"CrossSlopeVault", "SmoothSpanUnderside", "SmoothCrownUnderside", "IrregularRoots",
	"BranchUnderside", "OutsideSeam", "InsideSeam", "MovingGrip", "FixedGrip",
	"MovingPlatform", "FixedPlatform", "SteppedRockWest", "SteppedRockEast",
]
const REQUIRED_FIXTURES := [
	"FixtureRoutes/StepsAndGrades/GradeLanes/Grade30",
	"FixtureRoutes/IrregularRootCrossings",
	"FixtureRoutes/OverhangTests/OverhangFloor90",
	"FixtureRoutes/OverhangTests/OverhangRoof90",
	"FixtureRoutes/VaultTests/Vault050SideSlope",
	"FixtureRoutes/BranchGripAssembly",
	"FixtureRoutes/SeamRoutes/OutsideWrap",
	"FixtureRoutes/SeamRoutes/InsideWrap",
	"FixtureRoutes/StoneArch/SmoothSpan",
	"FixtureRoutes/ArrivalRootArch",
	"FixtureRoutes/CreekBankBoulder",
	"FixtureRoutes/Moving/MovingPlatform",
	"FixtureRoutes/Moving/FixedPlatform",
	"FixtureRoutes/Moving/RotatingGrip",
	"FixtureRoutes/Moving/FixedRotatingGripCounterpart",
]

var _checks := 0
var _failures := 0
var _gym: Node3D


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_gym = await LAB_HELPERS.open_gym(self)
	if not _check(_gym != null, "Rooftop Gym loads for the Movement Lab contract"):
		_finish()
		return
	var lab := LAB_HELPERS.lab(_gym)
	if not _check(lab != null and lab.name == "MovementLab",
		"The normal Gym scene owns the reusable MovementLab assembly"):
		_finish()
		return
	for marker_name in REQUIRED_STARTS:
		_check(LAB_HELPERS.route_start(lab, marker_name) != null,
			"Movement Lab exposes the %s route start" % marker_name)
	for fixture_path in REQUIRED_FIXTURES:
		_check(lab.get_node_or_null(fixture_path) != null,
			"Movement Lab contains %s" % fixture_path)
	await _check_dynamic_reset(lab)
	_finish()


func _check_dynamic_reset(lab: Node3D) -> void:
	var moving := lab.get_node_or_null("FixtureRoutes/Moving/MovingPlatform") as Node3D
	var rotating := lab.get_node_or_null("FixtureRoutes/Moving/RotatingGrip") as Node3D
	if not _check(moving != null and rotating != null
			and lab.has_method("reset_dynamic_fixtures"),
		"Movement Lab exposes resettable translating and rotating supports"):
		return
	lab.call("reset_dynamic_fixtures")
	var moving_phase := float(moving.call("fixture_phase_seconds"))
	var rotating_phase := float(rotating.call("fixture_phase_seconds"))
	# Phase zero places the translating deck at its positive extreme,
	# aligned with the fixed lane, and the rotating bar parallel to X.
	var moving_initial := lab.global_transform * Transform3D(Basis.IDENTITY, Vector3(9.7, 0.65, 6.7))
	var rotating_initial := lab.global_transform * Transform3D(Basis.IDENTITY, Vector3(12.5, 1.45, 2.5))
	for _tick in 40:
		await physics_frame
		await process_frame
	_check(not moving.global_transform.is_equal_approx(moving_initial)
		and not rotating.global_transform.is_equal_approx(rotating_initial)
		and not is_equal_approx(float(moving.call("fixture_phase_seconds")), moving_phase)
		and not is_equal_approx(float(rotating.call("fixture_phase_seconds")), rotating_phase),
		"The fixture pair translates and rotates during the Gym visit")
	# Freeze the fixture clocks after their motion check so sync_to_physics can
	# apply each requested reset pose before its next phase update.
	moving.set_physics_process(false)
	rotating.set_physics_process(false)
	lab.call("reset_dynamic_fixtures")
	var phases_reset := is_equal_approx(float(moving.call("fixture_phase_seconds")), moving_phase) \
		and is_equal_approx(float(rotating.call("fixture_phase_seconds")), rotating_phase)
	_check(phases_reset, "Reset returns the translating and rotating phase clocks immediately")
	await LAB_HELPERS.wait_ticks(self, 3)
	_check(moving.global_transform.is_equal_approx(moving_initial)
		and rotating.global_transform.is_equal_approx(rotating_initial),
		"After physics synchronization, reset restores the authored fixture poses")
	lab.call("reset_dynamic_fixtures")
	var repeated_phases_reset := is_equal_approx(float(moving.call("fixture_phase_seconds")), moving_phase) \
		and is_equal_approx(float(rotating.call("fixture_phase_seconds")), rotating_phase)
	_check(repeated_phases_reset, "A repeated reset restores both phase clocks immediately")
	await LAB_HELPERS.wait_ticks(self, 3)
	_check(moving.global_transform.is_equal_approx(moving_initial)
		and rotating.global_transform.is_equal_approx(rotating_initial),
		"Repeated fixture reset produces the same physics-synchronized poses")


func _check(condition: bool, description: String) -> bool:
	_checks += 1
	if not condition:
		_failures += 1
	printerr("FAIL: " + description) if not condition else print("PASS: " + description)
	return condition


func _finish() -> void:
	if is_instance_valid(_gym):
		_gym.queue_free()
	print("Movement Lab contract: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
