extends "res://tests/sandboxed_test.gd"
## Physics contact frames, support-local latches, release, and source priority.

const LEFT := ShSupportTarget.SLOT_LEFT_FOOT
const RIGHT := ShSupportTarget.SLOT_RIGHT_FOOT

var _failures := 0
var _fixture: Node3D
var _actor: CharacterBody3D
var _skeleton: Skeleton3D
var _profile := ShPoseRigProfile.new()
var _sensor := ShGroundFootSensor.new()
var _receiver := ShPoseReceiver.new()


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_fixture = Node3D.new()
	root.add_child(_fixture)
	_actor = CharacterBody3D.new()
	_fixture.add_child(_actor)
	_skeleton = Skeleton3D.new()
	_fixture.add_child(_skeleton)
	for bone in ["left", "right"]:
		var index := _skeleton.add_bone(bone)
		var offset := Vector3(-0.15 if bone == "left" else 0.15, 0.01, 0.0)
		_skeleton.set_bone_rest(index, Transform3D(Basis.IDENTITY, offset))
	_skeleton.reset_bone_poses()
	_profile.left_leg_bones = [&"a", &"b", &"left"]
	_profile.right_leg_bones = [&"a", &"b", &"right"]

	for degrees in [-20.0, 20.0]:
		await _test_slope(degrees)
	await _test_moving_support()
	await _test_support_change()
	await _test_default_moving_support()
	await _test_fast_approach()
	await _test_fast_toe_off()
	await _test_weight_transfer()
	await _test_braking_anchor()
	await _test_lift_and_reset()
	await _test_station_priority()
	_sensor.clear(_receiver)
	_receiver.clear_all()
	_fixture.free()
	print("=== SH GROUND FOOT SENSOR: %d failures ===" % _failures)
	quit(1 if _failures else 0)


func _box(body: PhysicsBody3D, pose: Transform3D) -> void:
	_fixture.add_child(body)
	body.global_transform = pose
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(8.0, 0.2, 8.0)
	shape.shape = box
	body.add_child(shape)


func _sync() -> void:
	await physics_frame
	await physics_frame


func _sample(speed: float, phase: float, facing: Vector3 = Vector3.FORWARD) -> void:
	# Walking contacts need two consecutive physics samples to measure sole speed.
	_sample_once(speed, phase, facing)
	await physics_frame
	_sample_once(speed, phase, facing)


func _sample_once(speed: float, phase: float, facing: Vector3 = Vector3.FORWARD) -> void:
	_sensor.update(_actor, _skeleton, _profile, _receiver, ShCharacterSnapshot.new(true, speed, 0.0, facing), phase)
	_receiver.validate_and_advance(0.1, Engine.get_physics_frames(), 0.06, 0.1, false)


func _test_slope(degrees: float) -> void:
	var basis := Basis(Vector3.RIGHT, deg_to_rad(degrees))
	var normal := basis.y
	var floor := StaticBody3D.new()
	_box(floor, Transform3D(basis, -normal * 0.1))
	await _sync()
	_sensor.mode = ShGroundFootSensor.Mode.IDLE_AND_SLOPES
	await _sample(1.8, 0.02)
	var target := _receiver.slot_target(LEFT)
	_check(target != null, "slope %.0f acquires ground" % degrees)
	if target != null:
		var world := target.resolve_world_transform(false)
		var expected_forward := (Vector3.FORWARD - normal * Vector3.FORWARD.dot(normal)).normalized()
		_check(world.basis.y.normalized().dot(normal) > 0.9999,
			"slope %.0f target up follows surface normal" % degrees)
		_check((-world.basis.z).normalized().dot(expected_forward) > 0.9999,
			"slope %.0f toe follows projected facing" % degrees)
	await _sample(1.8, 0.52)
	_check(_receiver.slot_target(LEFT) == null and _receiver.slot_target(RIGHT) != null,
		"slope %.0f releases swing foot and acquires stance foot" % degrees)
	_sensor.clear(_receiver)
	floor.free()
	await _sync()


func _test_moving_support() -> void:
	var platform := AnimatableBody3D.new()
	platform.sync_to_physics = false
	_box(platform, Transform3D(Basis.IDENTITY, Vector3(0, -0.1, 0)))
	await _sync()
	_sensor.mode = ShGroundFootSensor.Mode.FULL
	await _sample(1.8, 0.1)
	var target := _receiver.slot_target(LEFT)
	_check(target != null, "walking stance acquires moving support")
	_check(_receiver.slot_target(RIGHT) == null, "swing foot stays free during left stance")
	if target != null:
		var token := target.token
		var local := target.local_transform
		platform.global_transform = Transform3D(Basis(Vector3.UP, 0.35), Vector3(0.5, -0.1, 0.1))
		# Move the sampled foot over the same support, offset from its old plant.
		_skeleton.global_transform = Transform3D(Basis(Vector3.UP, 0.35), Vector3(0.54, 0.0, 0.1))
		_actor.global_transform = _skeleton.global_transform
		await _sync()
		await _sample(1.8, 0.12, -platform.global_basis.z)
		var held := _receiver.slot_target(LEFT)
		_check(held != null and held.token == token, "moving stance keeps token")
		if held != null:
			_check(held.local_transform.is_equal_approx(local), "moving stance keeps local position and orientation")
			var expected := platform.global_transform * local
			_check(held.resolve_world_transform(false).is_equal_approx(expected), "moving stance follows translation and yaw")
		await _sample(1.8, 0.6)
		_check(_receiver.slot_target(LEFT) == null and _receiver.slot_target(RIGHT) != null,
			"stance exit releases left and allows right acquisition")
	_sensor.clear(_receiver)
	_skeleton.global_transform = Transform3D.IDENTITY
	_actor.global_transform = Transform3D.IDENTITY
	platform.free()
	await _sync()
	_sensor.mode = ShGroundFootSensor.Mode.IDLE_AND_SLOPES
	var rotating := AnimatableBody3D.new()
	rotating.sync_to_physics = false
	_box(rotating, Transform3D(Basis.IDENTITY, Vector3(0, -0.1, 0)))
	await _sync()
	await _sample(1.8, 0.1)
	_check(_receiver.slot_target(LEFT) == null, "stationary rotation fixture stays free")
	rotating.rotation.y += 0.3
	await _sync()
	await _sample(1.8, 0.12)
	var rotated_target := _receiver.slot_target(LEFT)
	_check(rotated_target != null and rotated_target.get_support() == rotating,
		"pure rotation makes flat support eligible")
	_sensor.clear(_receiver)
	rotating.free()
	await _sync()


func _test_support_change() -> void:
	var first := AnimatableBody3D.new()
	first.sync_to_physics = false
	var second := StaticBody3D.new()
	var pose := Transform3D(Basis.IDENTITY, Vector3(0, -0.1, 0))
	_box(first, pose)
	_box(second, pose)
	second.collision_layer = 0
	await _sync()
	_sensor.mode = ShGroundFootSensor.Mode.FULL
	await _sample(1.8, 0.1)
	var original := _receiver.slot_target(LEFT)
	_check(original != null and original.get_support() == first, "first support acquired")
	var token := original.token if original != null else 0
	first.collision_layer = 0
	second.collision_layer = 1
	await _sync()
	await _sample(1.8, 0.12)
	var replaced := _receiver.slot_target(LEFT)
	_check(replaced == null or (replaced.token != token and replaced.get_support() == second),
		"support change releases the old plant")
	second.collision_layer = 0
	await _sync()
	await _sample(1.8, 0.12)
	_check(_receiver.slot_target(LEFT) == null, "missing support releases the plant")
	_sensor.clear(_receiver)
	first.free()
	second.free()
	await _sync()


func _test_default_moving_support() -> void:
	var platform := AnimatableBody3D.new()
	platform.sync_to_physics = false
	_box(platform, Transform3D(Basis.IDENTITY, Vector3(0, -0.1, 0)))
	await _sync()
	_sensor.mode = ShGroundFootSensor.Mode.IDLE_AND_SLOPES
	await _sample(1.8, 0.1)
	_check(_receiver.slot_target(LEFT) == null, "stationary flat animatable support stays free while walking")
	platform.position.x += 0.1
	await _sync()
	await _sample(1.8, 0.12)
	var target := _receiver.slot_target(LEFT)
	_check(target != null and target.get_support() == platform, "walking on moving support is eligible in default mode")
	if target != null:
		var local := target.local_transform
		var token := target.token
		platform.global_transform = Transform3D(Basis(Vector3.UP, 0.2), Vector3(0.2, -0.1, 0))
		_skeleton.global_position.x += 0.02
		await _sync()
		await _sample(1.8, 0.12)
		var held := _receiver.slot_target(LEFT)
		_check(held != null and held.token == token and held.local_transform.is_equal_approx(local),
			"default moving support retains its local plant")
	_sensor.clear(_receiver)
	_skeleton.global_transform = Transform3D.IDENTITY
	platform.free()
	await _sync()


func _test_station_priority() -> void:
	var floor := StaticBody3D.new()
	_box(floor, Transform3D(Basis.IDENTITY, Vector3(0, -0.1, 0)))
	await _sync()
	_sensor.mode = ShGroundFootSensor.Mode.IDLE_AND_SLOPES
	await _sample(1.8, 0.1)
	_check(_receiver.slot_target(LEFT) == null, "flat walking remains free in default mode")
	await _sample(0.0, 0.1)
	_check(_receiver.slot_target(LEFT) != null, "flat idle acquires ground")
	var station := ShSupportTarget.new(LEFT, floor, Transform3D.IDENTITY,
		ShSupportTarget.Intent.LOCKED, ShSupportTarget.Source.STATION, 0)
	var token := _receiver.acquire(station)
	await _sample(0.0, 0.1)
	_sensor.clear(_receiver)
	_check(token > 0 and _receiver.slot_token(LEFT) == token, "ground update and clear preserve station priority")
	_receiver.clear_all()
	# Another ground producer can use the same source without sharing ownership.
	var foreign := ShSupportTarget.new(LEFT, floor, Transform3D.IDENTITY,
		ShSupportTarget.Intent.LOCKED, ShSupportTarget.Source.GROUND, -10)
	var foreign_token := _receiver.acquire(foreign)
	await _sample(0.0, 0.1)
	_sensor.clear(_receiver)
	_check(foreign_token > 0 and _receiver.slot_token(LEFT) == foreign_token,
		"sensor preserves another ground producer's token")
	_receiver.clear_all()
	floor.free()
	await _sync()


func _test_fast_approach() -> void:
	var floor := StaticBody3D.new()
	_box(floor, Transform3D(Basis.IDENTITY, Vector3(0, -0.1, 0)))
	await _sync()
	_sensor.mode = ShGroundFootSensor.Mode.FULL
	# During late swing the foot travels rapidly even when its sole is low.
	# At stance the world-space foot stops while the actor continues forward.
	var offsets := [-0.40, -0.30, -0.20, -0.10, -0.0467, 0.0066, 0.0599]
	var phases := [0.90, 0.92, 0.94, 0.96, 0.98, 0.0, 0.02]
	for i in offsets.size():
		_actor.position.z = -float(i) * 3.2 / 60.0
		_skeleton.position.z = _actor.position.z + float(offsets[i])
		await physics_frame
		_sample_once(3.2, float(phases[i]))
		if i < 4:
			_check(_receiver.slot_target(LEFT) == null, "fast low swing stays free at sample %d" % i)
	var planted := _receiver.slot_target(LEFT)
	_check(planted != null, "slowing foot acquires during genuine stance")
	_sensor.clear(_receiver)
	_actor.position = Vector3.ZERO
	_skeleton.position = Vector3.ZERO
	floor.free()
	await _sync()


func _test_fast_toe_off() -> void:
	var floor := StaticBody3D.new()
	_box(floor, Transform3D(Basis.IDENTITY, Vector3(0, -0.1, 0)))
	await _sync()
	_sensor.mode = ShGroundFootSensor.Mode.FULL
	# A low foot begins to rise before the broad stance window ends.
	for scenario in [{"speed": 4.8, "braking": false}, {"speed": 3.2, "braking": false},
			{"speed": 1.8, "braking": false}, {"speed": 4.8, "braking": true}]:
		var speed: float = scenario.speed
		var braking: bool = scenario.braking
		var intent := Vector2.ZERO if braking else Vector2(0, 1)
		_skeleton.position.y = 0.03
		await physics_frame
		_sample_travel_once(speed, 0.145, intent)
		await physics_frame
		_sample_travel_once(speed, 0.15, intent)
		_check(_receiver.slot_target(LEFT) != null, "low foot acquires before toe off")
		_skeleton.position.y = 0.042
		await physics_frame
		_sample_travel_once(speed, 0.159, intent)
		if speed >= ShGroundFootSensor.FAST_TRAVEL_SPEED and not braking:
			_check(_receiver.slot_target(LEFT) == null, "rising fast foot releases before the stance window ends")
			_skeleton.position.y = 0.03
			await physics_frame
			_sample_travel_once(speed, 0.16, intent)
			_check(_receiver.slot_target(LEFT) == null, "released toe cannot relatch in the same stance")
		else:
			_check(_receiver.slot_target(LEFT) != null, "walking, jogging and braking retain their anchors")
		_sensor.clear(_receiver)
		_receiver.clear_all()
	# A rising sample must not prevent the first acquisition of a valid stance.
	_skeleton.position.y = 0.03
	await physics_frame
	_sample_travel_once(4.8, 0.145, Vector2(0, 1))
	_skeleton.position.y = 0.042
	await physics_frame
	_sample_travel_once(4.8, 0.159, Vector2(0, 1))
	_check(_receiver.slot_target(LEFT) != null, "rising foot can acquire its first contact")
	_sensor.clear(_receiver)
	_skeleton.position.y = 0.0
	floor.free()
	await _sync()


func _sample_travel_once(speed: float, phase: float, intent: Vector2) -> void:
	var state := ShCharacterSnapshot.new(true, speed, 0.0, Vector3.FORWARD,
		false, false, false, Vector2.ZERO, Vector2.ZERO, intent)
	_sensor.update(_actor, _skeleton, _profile, _receiver, state, phase)
	_receiver.validate_and_advance(0.1, Engine.get_physics_frames(), 0.06, 0.1, false)


func _test_weight_transfer() -> void:
	var floor := StaticBody3D.new()
	_box(floor, Transform3D(Basis.IDENTITY, Vector3(0, -0.1, 0)))
	await _sync()
	_sensor.mode = ShGroundFootSensor.Mode.FULL
	await _sample(1.8, 0.10)
	# Sample a sequence of ticks through the weight transfer, including the
	# incoming foot's fast approach before it becomes stationary.
	var right_idx := _skeleton.find_bone("right")
	var right_pose := _skeleton.get_bone_pose_position(right_idx)
	_skeleton.set_bone_pose_position(right_idx, right_pose + Vector3.RIGHT * 0.03)
	await physics_frame
	_sample_once(1.8, 0.22)
	_check(_receiver.slot_target(RIGHT) == null, "moving incoming sole stays free")
	var overlap_ticks := 0
	for phase in [0.23, 0.24, 0.25, 0.27, 0.29, 0.31]:
		await physics_frame
		_sample_once(1.8, float(phase))
		if _receiver.slot_target(LEFT) != null and _receiver.slot_target(RIGHT) != null:
			overlap_ticks += 1
	_check(overlap_ticks >= 2, "both feet support weight across several transfer ticks")
	_check(_receiver.slot_target(LEFT) == null and _receiver.slot_target(RIGHT) != null,
		"outgoing foot releases after transfer")
	_sensor.clear(_receiver)
	_skeleton.set_bone_pose_position(right_idx, right_pose)
	floor.free()
	await _sync()


func _test_braking_anchor() -> void:
	var floor := StaticBody3D.new()
	_box(floor, Transform3D(Basis.IDENTITY, Vector3(0, -0.1, 0)))
	await _sync()
	_sensor.mode = ShGroundFootSensor.Mode.FULL
	await _sample(1.8, 0.1)
	var planted := _receiver.slot_target(LEFT)
	_check(planted != null, "travel contact exists before braking")
	if planted != null:
		var token := planted.token
		var anchor := planted.local_transform
		# The animated sole continues to move slightly as speed falls to zero.
		for i in 4:
			_skeleton.position.z -= 0.01
			await physics_frame
			_sample_once(0.0, 0.1)
			var held := _receiver.slot_target(LEFT)
			_check(held != null and held.token == token and held.local_transform.is_equal_approx(anchor),
				"braking preserves the original support-local anchor")
	_sensor.clear(_receiver)
	_skeleton.position = Vector3.ZERO
	floor.free()
	await _sync()


func _test_lift_and_reset() -> void:
	var floor := StaticBody3D.new()
	_box(floor, Transform3D(Basis.IDENTITY, Vector3(0, -0.1, 0)))
	await _sync()
	_sensor.mode = ShGroundFootSensor.Mode.FULL
	await _sample(1.8, 0.1)
	_check(_receiver.slot_target(LEFT) != null, "initial stance acquired")
	_skeleton.position.y = 0.12
	await _sample(1.8, 0.12)
	_check(_receiver.slot_target(LEFT) == null, "lift beyond exit height releases")
	_skeleton.position.y = 0.0
	await _sample(1.8, 0.12)
	_check(_receiver.slot_target(LEFT) == null, "lifted foot waits for next stance")
	await _sample(1.8, 0.5)
	await _sample(1.8, 0.0)
	_check(_receiver.slot_target(LEFT) != null, "next stance can acquire again")
	_sensor.update(_actor, _skeleton, _profile, _receiver, ShCharacterSnapshot.new(true, 1.8), 0.0, true)
	_check(_receiver.slot_target(LEFT) == null and _receiver.slot_target(RIGHT) == null,
		"direction cut releases contacts")
	await _sample(0.0, 0.0)
	_sensor.update(_actor, _skeleton, _profile, _receiver, ShCharacterSnapshot.new(false), 0.0)
	_check(_receiver.slot_target(LEFT) == null and _receiver.slot_target(RIGHT) == null,
		"airborne state releases contacts")
	await _sample(1.8, 0.1)
	_actor.position.z -= ShGroundFootSensor.MAX_TRAILING_DISTANCE + 0.05
	await _sample(1.8, 0.12)
	_check(_receiver.slot_target(LEFT) == null, "trailing foot releases when the actor moves beyond reach")
	_actor.position = Vector3.ZERO
	await _sample(1.8, 0.12)
	_check(_receiver.slot_target(LEFT) == null, "overextended foot waits for next stance")
	_sensor.clear(_receiver)
	floor.free()
	await _sync()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL ", message)
