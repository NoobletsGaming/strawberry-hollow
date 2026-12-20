extends "res://tests/sandboxed_test.gd"

## The Rooftop Climb Tower is climbed on ordinary ledges (#284): Chibi catches a hold,
## shimmies to its end and stops there (never wrapping a corner), hops hold to hold with
## Up + Jump up to the roof, and hops down with Down + Jump. Every hop moves smoothly.

const RUNNER_SCENE := preload("res://features/runner/chibi_runner.tscn")
const TOWER_SCENE := preload("res://levels/rooftop_gym/stations/rooftop_climb_tower.tscn")
## +Z face of the tower (side 2): the runner faces -Z with camera yaw 0, so D is +X.
const FACE := 2
const FACE_Z := 2.40
## Largest body step per 60 Hz tick while hopping (about 4.2 m/s).
const MAX_HOP_STEP := 0.07

var _fixture := Node3D.new()
var _tower: Node3D
var _runner: ParkourController
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.add_child(_fixture)
	_add_box("Floor", Vector3(0, -0.15, 0), Vector3(14, 0.30, 14))
	_tower = TOWER_SCENE.instantiate() as Node3D
	_fixture.add_child(_tower)
	_runner = RUNNER_SCENE.instantiate() as ParkourController
	_fixture.add_child(_runner)
	await _ticks(12)

	_check(not _tower.is_in_group(&"climbable_wall"), "the tower is no longer a wall-climb surface")
	await _check_shimmy_stops_at_hold_end()
	await _check_corner_hold_stops()
	await _check_climb_to_roof()
	await _check_hop_down()

	_release_inputs()
	_fixture.queue_free()
	await _ticks(3)
	print("Tower ledge failures: ", _failures)
	quit(int(_failures > 0))


func _check_shimmy_stops_at_hold_end() -> void:
	var hold := _hold("LedgeHold_01_Side_%d_Positive" % FACE)
	if not await _hang_on(hold):
		return
	var hold_max_x := _hold_extent(hold).y
	var turned := false
	Input.action_press(&"move_right")
	for tick in 120:
		await _ticks(1)
		turned = turned or _runner.current_state == "LedgeCorner"
	var resting := _runner.global_position
	await _ticks(20)
	Input.action_release(&"move_right")
	await _ticks(6)
	_check(_runner.current_state == "LedgeHang" and _runner.ledge_support == hold and not turned,
		"holding Right shimmies to the hold's end and keeps the grip there")
	_check(_runner.global_position.distance_to(resting) < 0.02 and _runner.ledge_edge_point.x <= hold_max_x,
		"Chibi stops at the end of the hold instead of sliding past it")


func _check_corner_hold_stops() -> void:
	var hold := _hold("CornerHold_01_Side_%d_Positive" % FACE)
	if not await _hang_on(hold):
		return
	var turned := false
	Input.action_press(&"move_right")
	for tick in 120:
		await _ticks(1)
		turned = turned or _runner.current_state == "LedgeCorner"
	Input.action_release(&"move_right")
	await _ticks(6)
	_check(not turned and _runner.current_state == "LedgeHang" and _runner.ledge_support == hold
		and _runner.ledge_wall_normal.dot(Vector3.BACK) > 0.95,
		"at a tower corner Chibi stops at the hold's end and stays on her face")


func _check_climb_to_roof() -> void:
	if not await _hang_on(_hold("LedgeHold_01_Side_%d_Positive" % FACE)):
		return
	var hops := 0
	var max_step := 0.0
	var previous := _runner.global_position
	var previous_state := _runner.current_state
	var start_y := _runner.global_position.y
	Input.action_press(&"move_forward")
	for tick in 1500:
		if _runner.current_state == "LedgeHang" and _runner.ledge_hang_time > 0.12 \
				and not _runner.chibi_input.jump_held:
			_runner.chibi_input.set_touch_jump(true)
		else:
			_runner.chibi_input.set_touch_jump(false)
		await _ticks(1)
		if _runner.current_state == "LedgeTransfer":
			max_step = maxf(max_step, _runner.global_position.distance_to(previous))
		if previous_state == "LedgeTransfer" and _runner.current_state == "LedgeHang":
			hops += 1
		previous = _runner.global_position
		previous_state = _runner.current_state
		if _runner.current_state == "Locomotion" and _runner.is_on_floor():
			break
	Input.action_release(&"move_forward")
	_runner.chibi_input.set_touch_jump(false)
	await _ticks(10)
	_check(_runner.current_state == "Locomotion" and _runner.global_position.y > 7.9,
		"Up + Jump climbs hold to hold and pulls up onto the roof (%d hops)" % hops)
	_check(hops >= 10, "the climb takes a hop for each course (%d hops, start %.2f m)" % [hops, start_y])
	_check(max_step <= MAX_HOP_STEP, "climb hops move smoothly (largest step %.3f m)" % max_step)


func _check_hop_down() -> void:
	var source := _hold("LedgeHold_05_Side_%d_Negative" % FACE)
	if not await _hang_on(source):
		return
	var source_y := _runner.ledge_edge_point.y
	var max_step := 0.0
	var previous := _runner.global_position
	Input.action_press(&"move_back")
	await _ticks(2)
	_runner.chibi_input.set_touch_jump(true)
	await _ticks(2)
	_runner.chibi_input.set_touch_jump(false)
	var fell := false
	for tick in 60:
		await _ticks(1)
		max_step = maxf(max_step, _runner.global_position.distance_to(previous))
		previous = _runner.global_position
		fell = fell or _runner.current_state == "Locomotion"
		if _runner.current_state == "LedgeHang" and _runner.ledge_support != source:
			break
	Input.action_release(&"move_back")
	await _ticks(6)
	_check(not fell and _runner.current_state == "LedgeHang" and _runner.ledge_support != source
		and _runner.ledge_edge_point.y < source_y - 0.2,
		"Down + Jump hops to the hold below without letting go")
	_check(max_step <= MAX_HOP_STEP, "the hop down moves smoothly (largest step %.3f m)" % max_step)


func _hold(label: String) -> StaticBody3D:
	var hold := _tower.find_child(label, true, false) as StaticBody3D
	_check(hold != null, "tower has %s" % label)
	return hold


## Returns the hold's world X extent as (min, max).
func _hold_extent(hold: StaticBody3D) -> Vector2:
	var shape := (hold.get_node("CollisionShape3D") as CollisionShape3D).shape as BoxShape3D
	var half := shape.size.x * 0.5
	return Vector2(hold.global_position.x - half, hold.global_position.x + half)


func _hang_on(hold: StaticBody3D) -> bool:
	if hold == null:
		return false
	_release_inputs()
	var top := hold.global_position.y + 0.07
	var edge := Vector3(hold.global_position.x, top, FACE_Z)
	_runner.rotation.y = 0.0
	_runner.camera_ctrl.yaw = 0.0
	_runner.reset_for_respawn(edge + Vector3(0.0, -0.62, 0.49))
	await _ticks(2)
	if _runner.current_state == "Locomotion":
		_runner.try_grab_ledge()
	await _ticks(14)
	var holding := _runner.current_state == "LedgeHang" and _runner.ledge_support == hold
	_check(holding, "Chibi catches %s as an ordinary ledge" % hold.name)
	return holding


func _add_box(label: String, position: Vector3, size: Vector3) -> StaticBody3D:
	var platform := StaticBody3D.new()
	platform.name = label
	platform.position = position
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	platform.add_child(collider)
	_fixture.add_child(platform)
	return platform


func _release_inputs() -> void:
	for action in [&"move_left", &"move_right", &"move_forward", &"move_back", &"jump"]:
		Input.action_release(action)
	if _runner != null:
		_runner.chibi_input.clear_touch_input()


func _ticks(count: int) -> void:
	for tick in count:
		await physics_frame


func _check(condition: bool, description: String) -> void:
	print(("PASS: " if condition else "FAIL: ") + description)
	if not condition:
		_failures += 1
