class_name RunnerFootprints
extends Node
## Chibi's feet as a `FootprintMaker`. A planted running or walking step
## (`ground_footstep_planted`) lands a print. While Chibi stands or settles, a
## loaded sole keeps the surface under it pressed (moss), and lifting the foot
## releases it. A respawn (`ground_footsteps_reset`) clears the level's prints.

const FOOT_SIDES: Array[StringName] = [&"foot_l", &"foot_r"]
## A pressed sole that stays this close to its press keeps it.
const CONTACT_RADIUS := 0.045
## How far above and below the visible sole to look for the ground.
const SOLE_PROBE := 0.05

var maker: FootprintMaker
var _runner: ParkourController


func setup(runner: ParkourController) -> void:
	_runner = runner
	maker = FootprintMaker.new()
	maker.name = "FootprintMaker"
	add_child(maker)
	runner.ground_footstep_planted.connect(_on_footstep)
	runner.ground_footsteps_reset.connect(maker.reset)


func _on_footstep(side: StringName, position: Vector3, normal: Vector3, forward: Vector3, _support: Node3D,
		support_rid: RID) -> void:
	maker.plant(side, position, normal, forward, support_rid)


func _physics_process(_delta: float) -> void:
	if maker == null or maker.service == null or _runner.pose_mod == null:
		return
	var grounded := _runner.current_state == "Locomotion" and _runner.is_on_floor()
	var settling := grounded and _runner.resolved_planar_speed < _runner.config.run_anim_threshold
	for foot in FOOT_SIDES.size():
		var side := FOOT_SIDES[foot]
		var held := maker.held_at(side)
		var anchor := _runner.pose_mod.get_ground_contact_target_world(foot, Vector3.INF)
		if grounded and held.is_finite() and anchor.is_finite() and anchor.distance_to(held) < CONTACT_RADIUS:
			continue
		if settling and _settle(foot, side, held):
			continue
		if held.is_finite():
			maker.release(side)


## A still, loaded sole: keep its press, or press the surface under it.
func _settle(foot: int, side: StringName, held: Vector3) -> bool:
	var sole := _runner.pose_mod.get_visible_sole_world(foot)
	if not sole.is_finite():
		return false
	if held.is_finite() and sole.distance_to(held) < CONTACT_RADIUS:
		return true
	# Idle shoes lack gait anchors. Confirm the sole touches the ground, so
	# standing on a prop above a pressable surface leaves it undisturbed.
	var ray := PhysicsRayQueryParameters3D.create(
		sole + Vector3.UP * SOLE_PROBE, sole - Vector3.UP * SOLE_PROBE, 1, [_runner.get_rid()])
	var hit := _runner.get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty() or WaterBody3D.find_at(_runner, hit.position, _runner.get_active_water()) != null:
		return false
	return maker.hold(side, hit.position, -_runner.visual_pivot.global_basis.z, hit.rid)
