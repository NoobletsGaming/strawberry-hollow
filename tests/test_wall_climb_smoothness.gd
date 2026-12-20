extends "res://tests/sandboxed_test.gd"

## Measures how smoothly the wall-climb pose moves through a tower mount, a
## two-hand side-hop catch and a one-hand side-hop catch (#282): the largest
## single-tick jump in a hand target, a hand weight and the lean.

const TOWER_SCENE := preload("res://levels/rooftop_gym/stations/rooftop_climb_tower.tscn")
const RUNNER_SCENE := preload("res://features/runner/chibi_runner.tscn")
const MOTION := preload("res://features/runner/climbing/wall_climb_motion.gd")

## Largest one-tick hand target move, scaled by how firmly the hand grips
## (before #282 a side-hop catch moved a gripping hand 0.19 m in one tick).
const MAX_HAND_STEP := 0.08
## Largest one-tick change in a hand's grip weight (was 1.0 on a one-hand catch).
const MAX_WEIGHT_STEP := 0.25
const MAX_LEAN_STEP := 6.0

var _failures := 0
var _runner: ParkourController
var _previous: Dictionary = {}
var _metrics: Dictionary = {}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	Engine.physics_ticks_per_second = 60
	var test_root := Node3D.new()
	root.add_child(test_root)
	_add_floor(test_root)
	test_root.add_child(TOWER_SCENE.instantiate())
	_runner = RUNNER_SCENE.instantiate() as ParkourController
	test_root.add_child(_runner)
	await _frames(12)

	_check_trailing_hand_rule()
	await _measure("mount", _mount)
	await _measure("two-hand side hop", _two_hand_hop)
	await _measure("one-hand side hop", _one_hand_hop)

	if _failures == 0:
		print("PASS: wall climb smoothness checks")
	else:
		push_error("%d wall climb smoothness check(s) failed" % _failures)
	test_root.queue_free()
	await _frames(2)
	quit(_failures)


## The #270 catch order: the lower grip closes first, then at equal height the
## nearer one; level, equidistant grips close together.
func _check_trailing_hand_rule() -> void:
	var motion = MOTION.new()
	motion.setup(_runner, _runner.collision_shape, _runner.pose_mod.get_wall_climb_limb_offsets(),
		_runner.pose_mod.get_wall_climb_limb_lengths(), ChibiPoseModifier.WALL_CLIMB_BODY_INSET)
	motion.frame = Basis.IDENTITY
	var feet := Vector3.ZERO
	var left: Vector3 = motion._joint_origin(0, feet) + Vector3(0.0, 0.3, -0.1)
	var right: Vector3 = motion._joint_origin(1, feet) + Vector3(0.0, 0.3, -0.1)
	var level: Array[Dictionary] = [{"point": left}, {"point": right}, {}, {}]
	var right_high: Array[Dictionary] = [{"point": left}, {"point": right + Vector3.UP * 0.05}, {}, {}]
	var left_high: Array[Dictionary] = [{"point": left + Vector3.UP * 0.05}, {"point": right}, {}, {}]
	var right_far: Array[Dictionary] = [{"point": left}, {"point": right + Vector3.RIGHT * 0.2}, {}, {}]
	_check(motion._trailing_catch_hand(level, feet) == -1, "Level grips catch together")
	_check(motion._trailing_catch_hand(right_high, feet) == 1, "A higher right grip catches second")
	_check(motion._trailing_catch_hand(left_high, feet) == 0, "A higher left grip catches second")
	_check(motion._trailing_catch_hand(right_far, feet) == 1, "A further grip at equal height catches second")


func _measure(label: String, action: Callable) -> void:
	_runner.chibi_input.clear_touch_input()
	_runner.reset_for_respawn(Vector3(0.0, 0.035, -3.06))
	_runner.rotation.y = 0.0
	_runner.velocity = Vector3.ZERO
	await _frames(4)
	_previous = {}
	_metrics = {"hand": 0.0, "weight": 0.0, "lean": 0.0, "ticks": 0}
	var ok: bool = await action.call()
	print("%s: max hand step %.3f m, weight step %.2f, lean step %.1f deg over %d ticks" % [
		label, _metrics["hand"], _metrics["weight"], _metrics["lean"], _metrics["ticks"],
	])
	_check(ok, "%s completes" % label)
	_check(_metrics["hand"] <= MAX_HAND_STEP, "%s: no hand target pops (%.3f m)" % [label, _metrics["hand"]])
	_check(_metrics["weight"] <= MAX_WEIGHT_STEP, "%s: no hand weight pops (%.2f)" % [label, _metrics["weight"]])
	_check(_metrics["lean"] <= MAX_LEAN_STEP, "%s: no lean pops (%.1f deg)" % [label, _metrics["lean"]])


func _mount() -> bool:
	var mounted := _runner._try_mount_wall(Vector3.BACK, true)
	await _sample(30)
	return mounted and _runner._wall_climb.phase == MOTION.Phase.HOLD


func _two_hand_hop() -> bool:
	if not await _mount():
		return false
	var wall := _runner._wall_climb
	_runner.chibi_input.set_touch_move(Vector2.RIGHT)
	for _frame in 720:
		if wall.has_pending_lateral_gap():
			break
		await _sample(1)
	_runner.chibi_input.set_touch_jump(true)
	await _sample(2)
	_runner.chibi_input.set_touch_jump(false)
	for _frame in 48:
		if not wall.is_lateral_gap_flight() or wall.can_catch_lateral_gap_two_handed(Vector2.RIGHT):
			break
		await _sample(1)
	_runner.chibi_input.set_touch_jump(true)
	await _sample(2)
	_runner.chibi_input.set_touch_jump(false)
	_runner.chibi_input.set_touch_move(Vector2.ZERO)
	await _sample(40)
	return wall.phase == MOTION.Phase.HOLD and not wall.contacts[0].is_empty() and not wall.contacts[1].is_empty()


func _one_hand_hop() -> bool:
	if not await _mount():
		return false
	var wall := _runner._wall_climb
	_runner.chibi_input.set_touch_move(Vector2.RIGHT)
	for _frame in 720:
		if wall.has_pending_lateral_gap():
			break
		await _sample(1)
	_runner.chibi_input.set_touch_jump(true)
	await _sample(2)
	_runner.chibi_input.set_touch_jump(false)
	for _frame in 48:
		if wall.is_lateral_gap_catch_ready():
			break
		await _sample(1)
	_runner.chibi_input.set_touch_move(Vector2.LEFT)
	await _sample(6)
	_runner.chibi_input.set_touch_move(Vector2.ZERO)
	await _sample(40)
	return wall.phase == MOTION.Phase.HOLD and not wall.contacts[1].is_empty() and wall.contacts[0].is_empty()


## Steps physics `count` ticks, recording the submitted pose's largest per-tick
## change. A hand target move counts in proportion to its weaker grip weight.
func _sample(count: int) -> void:
	for _tick in count:
		await _frames(1)
		var pose := _runner.pose_mod
		var now := {
			"targets": pose._wall_targets_target.duplicate(),
			"weights": pose._wall_weights_target.duplicate(),
			"lean": pose._wall_lean_target,
			"active": _runner.is_wall_climbing(),
		}
		if not _previous.is_empty() and _previous["active"] and now["active"]:
			for hand in 2:
				var w0: float = _previous["weights"][hand]
				var w1: float = now["weights"][hand]
				_metrics["weight"] = maxf(_metrics["weight"], absf(w1 - w0))
				if w0 > 0.05 and w1 > 0.05:
					var step: float = (now["targets"][hand] as Vector3).distance_to(_previous["targets"][hand])
					_metrics["hand"] = maxf(_metrics["hand"], step * minf(w0, w1))
			_metrics["lean"] = maxf(_metrics["lean"], absf(float(now["lean"]) - float(_previous["lean"])))
			_metrics["ticks"] += 1
		_previous = now


func _add_floor(parent: Node3D) -> void:
	var floor := StaticBody3D.new()
	floor.collision_layer = 1
	var shape := BoxShape3D.new()
	shape.size = Vector3(80.0, 0.20, 80.0)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	floor.add_child(collision)
	floor.position.y = -0.10
	parent.add_child(floor)


func _frames(count: int) -> void:
	for _frame in count:
		await physics_frame
		await process_frame


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: %s" % message)
	else:
		_failures += 1
		push_error("FAIL: %s" % message)
