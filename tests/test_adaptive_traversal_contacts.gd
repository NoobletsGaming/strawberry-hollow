extends "res://tests/sandboxed_test.gd"

const RUNNER := preload("res://features/runner/chibi_runner.tscn")
const MAX_HAND_ERROR := 0.03
const SOURCE_EDGE := Vector3(-0.48, 1.65, 0.8)

var _fixture := Node3D.new()
var _support := AnimatableBody3D.new()
var _runner: ParkourController
var _samples := 0
var _worst_error := 0.0
var _failures := 0
var _moving := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.add_child(_fixture)
	_add_box(_fixture, StaticBody3D.new(), Vector3(0.0, -0.15, 0.0), Vector3(12.0, 0.3, 12.0))
	_add_box(_fixture, _support, Vector3(-0.825, 0.825, 0.0), Vector3(1.65, 1.65, 1.6))
	_runner = RUNNER.instantiate() as ParkourController
	_runner.adaptive_grounded_movement = true
	_fixture.add_child(_runner)
	await _ticks(3)
	_runner.anim_ctrl.set_adaptive_traversal_enabled(true)
	_runner.reset_for_respawn(SOURCE_EDGE + Vector3(0.0, -0.62, 0.49))
	await _ticks(2)
	if _runner.current_state == "Locomotion":
		_runner.try_grab_ledge()
	await _ticks(18)
	_check(_runner.current_state == "LedgeHang" and _runner.ledge_support == _support,
		"Adaptive reaches an ordinary unmarked moving ledge using the production grab")
	if _runner.current_state == "LedgeHang":
		var pose := _runner.pose_mod
		var skel := pose.get_skeleton()
		skel.skeleton_updated.connect(_sample_hands)
		var initial_anchor := _support.to_local(_runner.ledge_edge_point)
		_moving = true
		await _ticks(24)
		_check(_runner.current_state == "LedgeHang"
			and _support.to_local(_runner.ledge_edge_point).distance_to(initial_anchor) < 0.015,
			"The accepted ledge anchor follows support translation and rotation")
		_runner.chibi_input.set_touch_move(Vector2(-1.0, 0.0))
		await _ticks(6)
		_check(_runner.current_state == "LedgeShimmy", "Side input begins a reach on the moving support")
		_runner.chibi_input.set_touch_move(Vector2.ZERO)
		await _ticks(25)
		_check(_runner.current_state == "LedgeHang"
			and _support.to_local(_runner.ledge_edge_point).distance_to(initial_anchor) < 0.028,
			"Early release restores the original grip in the moving support frame")
		print("Adaptive ledge: %d supported hand samples, max %.4f m" % [_samples, _worst_error])
		_check(_samples >= 24 and _worst_error <= MAX_HAND_ERROR,
			"Planted mittens remain within 3 cm through hang, reach and pullback")
		if _runner.current_state == "LedgeHang":
			_samples = 0
			_worst_error = 0.0
			await _check_moving_mantle()
			print("Adaptive mantle: %d supported hand samples, max %.4f m" % [_samples, _worst_error])
			_check(_samples > 0 and _worst_error <= MAX_HAND_ERROR,
				"The authored mantle blend keeps the loaded grip within 3 cm until release")
		skel.skeleton_updated.disconnect(_sample_hands)
	await _check_disabled_ledge_collision()
	await _check_adjacent_ledge_cap()
	await _check_authored_gap()
	_fixture.queue_free()
	await _ticks(3)
	print("Adaptive traversal contact failures: %d" % _failures)
	quit(1 if _failures > 0 else 0)


func _check_moving_mantle() -> void:
	_runner.chibi_input.set_touch_move(Vector2(0.0, -1.0))
	_runner.chibi_input.set_touch_jump(true)
	await _ticks(2)
	_runner.chibi_input.set_touch_jump(false)
	_runner.chibi_input.set_touch_move(Vector2.ZERO)
	_check(_runner.current_state == "MantleUp", "Up plus fresh Jump starts the clear moving mantle")
	if _runner.current_state != "MantleUp":
		return
	_check(_runner.anim_ctrl.current_state == "AdaptiveMantle",
		"The real moving top-out uses the Adaptive authored mantle")
	var landing_local := _support.to_local(_runner._mantle_end)
	for _tick in 125:
		await _ticks(1)
		if _runner.current_state != "MantleUp":
			break
	_check(_runner.current_state == "Locomotion"
		and _support.to_global(landing_local).distance_to(_runner.global_position) < 0.05,
		"The swept mantle reaches its landing in the support's updated frame")


func _check_disabled_ledge_collision() -> void:
	_moving = false
	_support.rotation = Vector3.ZERO
	_support.position = Vector3(-0.825, 0.825, 0.0)
	await _ticks(2)
	_runner.rotation.y = 0.0
	_runner.reset_for_respawn(SOURCE_EDGE + Vector3(0.0, -0.62, 0.49))
	await _ticks(2)
	if _runner.current_state == "Locomotion":
		_runner.try_grab_ledge()
	await _ticks(18)
	_check(_runner.current_state == "LedgeHang" and _runner.ledge_support == _support,
		"The runner catches an ordinary ledge before its collision is removed")
	_support.collision_layer = 0
	await _ticks(4)
	_check(is_instance_valid(_support) and _runner.current_state == "Locomotion"
		and _runner.velocity.y < 0.0 and not _runner.get_contact_snapshot().active,
		"Disabling the attached ledge collision drops the runner and clears the contact")


func _check_adjacent_ledge_cap() -> void:
	_support.queue_free()
	_support = AnimatableBody3D.new()
	_add_box(_fixture, _support, Vector3(-0.825, 0.75, 0.0), Vector3(1.65, 1.50, 1.6))
	var cap := StaticBody3D.new()
	_add_box(_fixture, cap, Vector3(-0.825, 1.575, -0.02), Vector3(1.65, 0.15, 1.56))
	await _ticks(2)
	_runner.rotation.y = 0.0
	_runner.reset_for_respawn(SOURCE_EDGE + Vector3(0.0, -0.92, 0.49))
	await _ticks(2)
	if _runner.current_state == "Locomotion":
		_runner.try_grab_ledge()
	await _ticks(18)
	_check(_runner.current_state == "LedgeHang" and _runner.ledge_support == _support,
		"A seam between the wall and an adjacent cap preserves a real ledge hang (%s, %s at %s)"
		% [_runner.current_state, _runner.ledge_support, _runner.ledge_edge_point])
	cap.queue_free()
	await _ticks(5)
	_check(_runner.current_state == "Locomotion" and not _runner.get_contact_snapshot().active,
		"Removing the cap releases the old ledge even when its wall is still present")


func _check_authored_gap() -> void:
	_moving = false
	_support.queue_free()
	await _ticks(2)
	_add_box(_fixture, StaticBody3D.new(), Vector3(-0.825, 0.825, 0.0), Vector3(1.65, 1.65, 1.6))
	var destination := StaticBody3D.new()
	_add_box(_fixture, destination, Vector3(1.625, 0.90, 0.0), Vector3(1.45, 1.80, 1.6))
	_add_box(_fixture, StaticBody3D.new(), Vector3(0.16, 2.10, 0.27), Vector3(0.32, 4.20, 0.65))
	_add_box(_fixture, StaticBody3D.new(), Vector3(0.74, 2.10, 0.27), Vector3(0.32, 4.20, 0.65))
	_runner.global_rotation.y = 0.0
	_runner.camera_ctrl.yaw = 0.0
	_runner.reset_for_respawn(Vector3(-0.24, 1.03, 1.29))
	_runner.camera_ctrl.reset_after_teleport(true)
	await _ticks(2)
	if _runner.current_state == "Locomotion":
		_runner.try_grab_ledge()
	await _ticks(18)
	_runner.chibi_input.set_touch_move(Vector2.RIGHT)
	await _ticks(75)
	_runner.chibi_input.set_touch_jump(true)
	await _ticks(2)
	_runner.chibi_input.set_touch_jump(false)
	var saw_push := false
	var saw_flight := false
	var caught := false
	for _tick in 125:
		await _ticks(1)
		if _runner.current_state == "LedgeTransfer":
			saw_push = saw_push or _runner.anim_ctrl.current_state == "AdaptiveJumpStart"
			saw_flight = saw_flight or _runner.anim_ctrl.current_state == "AdaptiveJumpFlight"
			if saw_flight:
				_runner.chibi_input.set_touch_move(Vector2.LEFT)
		elif _runner.current_state == "LedgeHang" and _runner.ledge_support == destination:
			caught = _runner.get_contact_snapshot().catch_hand_count == 1
			break
	_runner.chibi_input.set_touch_move(Vector2.ZERO)
	_check(saw_push and saw_flight,
		"The accepted gap jump blends the authored push and airborne clips")
	_check(caught, "Opposite input still makes a confirmed one-hand catch")
	await _ticks(18)
	_check(_runner.current_state == "LedgeHang" and _runner.ledge_support == destination,
		"The destination remains supported after returning the stick to neutral")


func _add_box(parent: Node3D, body: PhysicsBody3D, center: Vector3, size: Vector3) -> void:
	var box := BoxShape3D.new()
	box.size = size
	var collision := CollisionShape3D.new()
	collision.shape = box
	body.add_child(collision)
	body.position = center
	parent.add_child(body)


func _sample_hands() -> void:
	var pose := _runner.pose_mod
	if not _moving or pose._ledge_weight < 0.90:
		return
	if pose.parkour_state == "MantleUp" and pose.mantle_alpha > pose.MANTLE_HAND_RELEASE_START:
		return
	var skel := pose.get_skeleton()
	var skel_world := skel.get_global_transform_interpolated()
	for side in 2:
		var arm: Object = pose._arms[side]
		if not arm.active or arm.shimmy_reaching or arm.grip.support != _support:
			continue
		var frame: Transform3D = arm.grip.world_transform(true)
		var scale := skel_world.basis.get_scale().abs()
		var target := frame.origin + (
			frame.basis.y * 0.0278 + frame.basis.z * 0.0342
		) * scale[scale.max_axis_index()]
		var wrist := (skel_world * skel.get_bone_global_pose(arm.bones[2])).origin
		_samples += 1
		_worst_error = maxf(_worst_error, wrist.distance_to(target))


func _ticks(count: int) -> void:
	for _tick in count:
		await physics_frame
		if _moving and is_instance_valid(_support):
			_support.position.x += 0.002
			_support.rotation.y += 0.0025
		await process_frame


func _check(condition: bool, description: String) -> void:
	print("PASS: " + description if condition else "FAIL: " + description)
	if not condition:
		_failures += 1
