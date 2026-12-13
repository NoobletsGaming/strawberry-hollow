extends SceneTree

## Samples the visible pose after the skeleton's complete modifier stack.
const LAB_HELPERS := preload("res://tests/movement_lab_test_helpers.gd")
const MAX_CONTACT_ERROR := 0.03
const LOADED_WEIGHT := 0.85

var _gym: Node3D
var _lab: Node3D
var _runner: ParkourController
var _root_start: Marker3D
var _support_group: Node3D
var _samples := 0
var _worst_error := 0.0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_gym = await LAB_HELPERS.open_gym(self)
	if not _check(_gym != null, "Rooftop Gym loads for the Movement Lab contact checks"):
		quit(1)
		return
	_lab = LAB_HELPERS.lab(_gym)
	_runner = LAB_HELPERS.runner(_gym)
	_root_start = LAB_HELPERS.route_start(_lab, "IrregularRoots")
	if not _check(_lab != null and _runner != null and _root_start != null,
		"Movement Lab provides the production runner and irregular-root start"):
		_finish()
		return
	var roots := _lab.get_node_or_null("FixtureRoutes/IrregularRootCrossings") as Node3D
	var rock := _lab.get_node_or_null("FixtureRoutes/CreekBankBoulder") as Node3D
	if not _check(roots != null and rock != null,
		"Movement Lab provides collision-backed irregular roots and fitted rock"):
		_finish()
		return
	LAB_HELPERS.set_profile(_runner, true)
	var binder := _runner.get_node("ChibiRigBinder") as ChibiRigBinder
	binder.skeleton.skeleton_updated.connect(_sample_supported_feet)
	var root_start_local := roots.to_local(_root_start.global_position)
	for x: float in [-0.30, -0.15]:
		var root_route := roots.to_global(Vector3(x, root_start_local.y, root_start_local.z))
		await _check_crossing(roots, root_route, 52, 1.0)
	# Start on the walkable facets of the collision-fitted rock and walk over the crest.
	for marker_name in ["SteppedRockWest"]:
		var marker := LAB_HELPERS.route_start(_lab, marker_name)
		if not _check(marker != null, "Movement Lab exposes %s rock approach" % marker_name):
			continue
		await _check_crossing(rock, marker.global_position, 34, 0.45)
	binder.skeleton.skeleton_updated.disconnect(_sample_supported_feet)
	_finish()


func _check_crossing(surfaces: Node3D, position: Vector3, ticks: int, input_amount: float) -> void:
	_runner.reset_for_respawn(_root_start.global_position)
	_runner.camera_ctrl.reset_after_teleport(true)
	await _ticks(3)
	_runner.reset_for_respawn(position)
	_runner.camera_ctrl.reset_after_teleport(true)
	var settled_on_floor := false
	for _tick in 36:
		await _ticks(1)
		if _runner.is_on_floor():
			settled_on_floor = true
			break
	_check(settled_on_floor, "Movement Lab route reaches grounded contact before its stride")
	if surfaces.name == "CreekBankBoulder" and not _check(_supported_by(surfaces),
		"Stepped-rock route start rests on the fitted rock collision"):
		return
	_samples = 0
	_worst_error = 0.0
	_support_group = surfaces
	_runner.chibi_input.set_touch_move(Vector2(0.0, -input_amount))
	await _ticks(ticks)
	_runner.chibi_input.set_touch_move(Vector2.ZERO)
	_support_group = null
	print("Moving grounded contacts on %s from %s: %d render samples, max %.4f m" % [
		surfaces.name, position, _samples, _worst_error,
	])
	_check(_samples >= 2 and _worst_error <= MAX_CONTACT_ERROR,
		"Moving Chibi keeps a loaded sole within 3 cm on %s collision" % surfaces.name)


func _sample_supported_feet() -> void:
	if not is_instance_valid(_support_group) or _runner.current_state != "Locomotion" \
			or Vector2(_runner.get_real_velocity().x, _runner.get_real_velocity().z).length() < 0.35:
		return
	var pose := _runner.pose_mod
	for side in 2:
		if pose.get_ground_foot_contact_weight(side) < LOADED_WEIGHT:
			continue
		# Read the accepted support before any probe that rejects a high error.
		var foot: Object = pose._ground_feet[side]
		var support: Node3D = foot.support
		if not foot.planted or not is_instance_valid(support) \
				or (support != _support_group and not _support_group.is_ancestor_of(support)):
			continue
		var target := pose.get_ground_contact_target_world(side)
		var sole := pose.get_visible_sole_world(side)
		_samples += 1
		_worst_error = maxf(_worst_error, target.distance_to(sole))


func _supported_by(surfaces: Node3D) -> bool:
	for collision_index in _runner.get_slide_collision_count():
		var collision := _runner.get_slide_collision(collision_index)
		var support := collision.get_collider() as Node
		if collision.get_normal().dot(Vector3.UP) > 0.65 \
			and is_instance_valid(support) \
			and (support == surfaces or surfaces.is_ancestor_of(support)):
			return true
	return false


func _ticks(count: int) -> void:
	for _tick in count:
		await physics_frame
		await process_frame


func _finish() -> void:
	if is_instance_valid(_gym):
		_gym.queue_free()
	await _ticks(2)
	print("Movement Lab traversal contact checks: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, description: String) -> bool:
	print("PASS: " + description if condition else "FAIL: " + description)
	if not condition:
		_failures += 1
	return condition
