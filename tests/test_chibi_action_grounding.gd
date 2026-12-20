extends "res://tests/sandboxed_test.gd"
## Action presentation must leave the motor and its transitions unchanged.

const CHIBI := preload("res://features/character/chibi.tscn")
const ActionGrounding := preload("res://features/character/chibi_action_grounding.gd")
const NoActionGrounding := preload("res://tools/character_baseline/chibi_no_action_grounding.gd")
const SkinProbe := preload("res://tools/character_baseline/chibi_skin_contact_probe.gd")
var _failed := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_action_pose_contract()
	for slope in [0.0, 0.1, -0.1, 10.0, -10.0, 15.0, -15.0, 20.0, -20.0]:
		for roll in [false, true]:
			await _case(slope, roll, false)
	for slope in [0.0, -20.0]:
		await _case(slope, true, false, 5.5)
	await _case(0.0, false, true)
	await _case(0.0, true, true)
	print("=== CHIBI ACTION GROUNDING: %s ===" % ("FAIL" if _failed else "PASS"))
	quit(1 if _failed else 0)


func _test_action_pose_contract() -> void:
	var actor := CHIBI.instantiate() as ShCharacter3D
	root.add_child(actor)
	var presenter := actor.get_node("AnimationPresenter") as ChibiAnimationPresenter
	var skeleton := presenter.pose_modifier.get_skeleton()
	var action := ActionGrounding.new()
	action.bind_skeleton(skeleton)
	var calls: Array[Dictionary] = []
	var record := func(_s: Skeleton3D, bone: int, x: float, y: float, z: float) -> void:
		calls.append({"bone": bone, "rotation": Vector3(x, y, z)})
	for slope in [0.0, 20.0, -20.0]:
		var normal := Basis(Vector3.RIGHT, deg_to_rad(slope)).y
		for roll in [false, true]:
			action.reset()
			calls.clear()
			var state := ShCharacterSnapshot.new(true, 1.8, 0.0, Vector3.FORWARD, false, not roll, roll)
			for _tick in 12:
				action.update(state, 1.0 / 60.0, normal, Vector3.ZERO, 0.85, 0.8)
			_check(action.is_active(), "supported action activates")
			var height := action.apply_pose(skeleton, record)
			var lower_bound := -ActionGrounding.MAX_ROLL_DROP if roll else -ActionGrounding.MAX_HEIGHT_ADJUST
			_check(is_finite(height) and height >= lower_bound - 0.0001
				and height <= ActionGrounding.MAX_HEIGHT_ADJUST + 0.0001,
				"action height stays bounded")
			var expected_bone := skeleton.find_bone("spine_01" if roll else "calf_l")
			_check(_has_rotation(calls, expected_bone), "action bends the intended joints")
			if slope != 0.0:
				var pelvis := skeleton.find_bone("pelvis")
				_check(_has_rotation(calls, pelvis), "grade correction reaches pelvis")
			var grounded := ShCharacterSnapshot.new(true)
			action.update(grounded, 0.02, normal, Vector3.ZERO, 0.85, 0.8)
			_check(action.is_active(), "action correction blends out on grounded recovery")
			action.update(grounded, 0.2, normal, Vector3.ZERO, 0.85, 0.8)
			_check(not action.is_active(), "action correction finishes its recovery")
			action.update(state, 0.02, normal, Vector3.ZERO, 0.85, 0.8)
			action.update(ShCharacterSnapshot.new(false), 1.0 / 60.0, normal, Vector3.ZERO, 0.85, 0.8)
			_check(not action.is_active() and action.apply_pose(skeleton, record) == 0.0,
				"airborne interruption clears action correction")
			action.update(state, 0.02, normal, Vector3.ZERO, 0.85, 0.8)
			action.update(ShCharacterSnapshot.new(true, 0.0, 0.0, Vector3.FORWARD, true),
				1.0 / 60.0, normal, Vector3.ZERO, 0.85, 0.8)
			_check(not action.is_active(), "reset clears action correction immediately")
	action.reset()
	actor.free()


func _has_rotation(calls: Array[Dictionary], bone: int) -> bool:
	for entry in calls:
		if entry.bone == bone and (entry.rotation as Vector3).length() > 0.001:
			return true
	return false


func _case(slope: float, roll: bool, interrupt: bool, jump_speed := 7.0) -> void:
	var fixture := Node3D.new()
	root.add_child(fixture)
	var floor := StaticBody3D.new()
	var basis := Basis(Vector3.RIGHT, deg_to_rad(slope))
	floor.transform = Transform3D(basis, -basis.y * 0.5)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(20, 1, 40)
	shape.shape = box
	floor.add_child(shape)
	fixture.add_child(floor)
	var actors: Array[ShCharacter3D] = []
	for x in [-2.0, 2.0]:
		var actor := CHIBI.instantiate() as ShCharacter3D
		actor.collision_layer = 0
		fixture.add_child(actor)
		actor.jump_velocity = jump_speed if roll else 5.5
		actors.append(actor)
	var presenter := actors[0].get_node("AnimationPresenter") as ChibiAnimationPresenter
	var control := actors[1].get_node("AnimationPresenter") as ChibiAnimationPresenter
	control._accessory_motion._action_grounding = NoActionGrounding.new()
	var samples: Array[Dictionary] = []
	var probe := SkinProbe.new()
	if not interrupt:
		probe.bind(presenter.pose_modifier.get_skeleton())
		presenter.pose_modifier.modification_processed.connect(func() -> void:
			var state := actors[0].snapshot()
			if state.sliding or state.rolling:
				samples.append({
					"skin": probe.measure(floor),
					"height": presenter._accessory_motion._action_grounding._height_shift,
					"tick": Engine.get_physics_frames(),
				})
		)
	var starts: Array[Vector3] = [Vector3(-2, 0.06, 0), Vector3(2, 0.06, 0)]
	for i in 2:
		actors[i].reset_to(Transform3D(Basis.IDENTITY, starts[i]))
	for _i in 8:
		await physics_frame
	var requested_roll := false
	var action_ticks := 0
	var recovery_ticks := 0
	var reset_done := false
	for tick in (145 if roll else 90):
		var jump := roll and tick == 15
		var slide := not roll and tick >= 25 and tick < 55
		var state := actors[0].snapshot()
		if roll and not requested_roll and not state.grounded and state.vertical_speed < -3.0:
			slide = true
			requested_roll = true
		var speed := 1.8 if roll else 4.8
		for actor in actors:
			actor.set_intent(Vector3.FORWARD * speed / 4.8 if tick >= 8 else Vector3.ZERO, jump, slide)
		await physics_frame
		var a := actors[0].snapshot()
		var b := actors[1].snapshot()
		_check(a.sliding == b.sliding and a.rolling == b.rolling and a.grounded == b.grounded,
			"action states match control on %.0f degree slope" % slope)
		var relative_a := actors[0].global_position - Vector3(-2, 0, 0)
		var relative_b := actors[1].global_position - Vector3(2, 0, 0)
		_check(relative_a.distance_to(relative_b) < 0.01, "capsule path matches control on %.0f degree slope" % slope)
		if a.sliding or a.rolling:
			action_ticks += 1
			for slot in [ShSupportTarget.SLOT_LEFT_FOOT, ShSupportTarget.SLOT_RIGHT_FOOT]:
				var target := presenter.pose_receiver.slot_target(slot)
				_check(target == null or target.source != ShSupportTarget.Source.GROUND,
					"action leaves feet free")
		elif action_ticks > 0 and a.grounded:
			recovery_ticks += 1
		if interrupt and action_ticks >= 5 and not reset_done:
			reset_done = true
			for i in 2:
				actors[i].reset_to(Transform3D(Basis.IDENTITY, starts[i]))
				actors[i].clear_intent()
			for _i in 3:
				await physics_frame
			_check(not actors[0].snapshot().sliding and not actors[0].snapshot().rolling, "reset interrupts action")
			for slot in [ShSupportTarget.SLOT_LEFT_FOOT, ShSupportTarget.SLOT_RIGHT_FOOT]:
				_check(presenter.pose_receiver.slot_target(slot) == null or
					presenter.pose_receiver.slot_target(slot).source != ShSupportTarget.Source.STATION,
					"reset leaves no station target")
			break
	_check(action_ticks >= 5, "requested action entered on %.0f degree slope" % slope)
	if interrupt:
		_check(reset_done, "interruption was exercised")
	else:
		_check(recovery_ticks > 0, "grounded recovery on %.0f degree slope" % slope)
		_check_skin_contacts(samples, roll, slope)
	fixture.free()


func _check_skin_contacts(samples: Array[Dictionary], roll: bool, slope: float) -> void:
	_check(samples.size() >= 10, "skinned action contacts sampled on %.0f degree slope" % slope)
	if samples.is_empty():
		return
	var support := INF
	var head := INF
	var shoe := INF
	var back := INF
	var belly := INF
	var hand := INF
	var thigh := INF
	var calf := INF
	var largest_air_gap := 0.0
	var largest_height_step := 0.0
	var previous_height := 0.0
	var previous_tick := -1
	var slide_support: Array[float] = []
	for sample in samples:
		var skin: Dictionary = sample.skin
		var a: float = skin["back" if roll else "belly"].clearance_m
		var b: float = skin["shoulder" if roll else "forearm"].clearance_m
		support = minf(support, minf(a, b))
		head = minf(head, skin.head.clearance_m)
		shoe = minf(shoe, skin.shoe.clearance_m)
		back = minf(back, skin.back.clearance_m)
		belly = minf(belly, skin.belly.clearance_m)
		hand = minf(hand, skin.hand.clearance_m)
		thigh = minf(thigh, skin.thigh.clearance_m)
		calf = minf(calf, skin.calf.clearance_m)
		var nearest := INF
		for region: Dictionary in skin.values():
			nearest = minf(nearest, region.clearance_m)
		largest_air_gap = maxf(largest_air_gap, nearest)
		if previous_tick >= 0:
			var ticks_elapsed := maxi(1, int(sample.tick) - previous_tick)
			largest_height_step = maxf(largest_height_step,
				absf(float(sample.height) - previous_height) / ticks_elapsed)
		previous_height = sample.height
		previous_tick = sample.tick
		slide_support.append(minf(a, b))
	_check(head > 0.0, "head clears support on %.0f degree slope" % slope)
	_check(shoe >= -0.02, "shoes stay within action clearance tolerance on %.0f degree slope" % slope)
	_check(back >= -0.02, "back stays within action clearance tolerance on %.0f degree slope" % slope)
	if roll:
		_check(thigh >= -0.005, "rolling thighs clear support on %.0f degree slope" % slope)
		_check(hand >= -0.02, "rolling hands clear support on %.0f degree slope" % slope)
		_check(largest_air_gap <= 0.14, "roll stays close to support on %.0f degree slope" % slope)
		_check(largest_height_step <= 0.14, "roll pelvis changes smoothly on %.0f degree slope" % slope)
		_check(support <= 0.06 and support >= -0.06,
			"roll reaches back or shoulder support on %.0f degree slope" % slope)
	else:
		_check(hand >= -0.005, "sliding hands clear support on %.0f degree slope" % slope)
		_check(thigh >= -0.002 and calf >= -0.002,
			"sliding legs clear support on %.0f degree slope" % slope)
		slide_support.sort()
		_check(belly >= -0.01, "sliding belly clears support on %.0f degree slope" % slope)
		_check(support >= -0.04 and slide_support[slide_support.size() / 2] <= 0.05,
			"slide settles onto belly or forearm on %.0f degree slope" % slope)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failed = true
		printerr("FAIL ", message)
