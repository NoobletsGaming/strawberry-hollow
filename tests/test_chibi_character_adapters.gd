extends "res://tests/sandboxed_test.gd"

const CHIBI_PLAYER_SCENE := preload("res://features/character/chibi_player.tscn")
const STRAWBERRY_PICKUP_SCENE := preload("res://features/items/strawberry/strawberry_pickup.tscn")
const GYM_SCENE := preload("res://levels/rooftop_gym/rooftop_parkour_gym.tscn")
const PickupItem := preload("res://features/items/scripts/pickup_item.gd")
const RunnerWindField3D := preload("res://features/runner/movement/wind_field_3d.gd")

var _failures: Array[String] = []


class TestWindField extends RunnerWindField3D:
	var active := true
	var bounds := AABB(Vector3(-3.0, -1.0, -3.0), Vector3(6.0, 6.0, 6.0))
	var flow := Vector3(3.0, 0.0, 0.0)

	func contains_point(world_position: Vector3) -> bool:
		return active and bounds.has_point(world_position)

	func flow_velocity_at(_world_position: Vector3) -> Vector3:
		return flow if active else Vector3.ZERO

	func get_flow_direction() -> Vector3:
		return flow.normalized() if not flow.is_zero_approx() else Vector3.ZERO

	func get_reference_speed() -> float:
		return 3.0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _test_absent_services()
	await _test_pickup_carry_and_world_events()
	await _test_wind_adapter()
	await _test_repeated_gym_mounts()
	if _failures.is_empty():
		print("PASS chibi character adapters")
		quit(0)
		return
	for failure in _failures:
		printerr("FAIL " + failure)
	quit(1)


func _test_absent_services() -> void:
	var root := _build_test_floor()
	var player := CHIBI_PLAYER_SCENE.instantiate() as ChibiPlayer
	player.capture_pointer_on_ready = false
	root.add_child(player)
	await _step_ticks(10)

	_check(not player.chibi.has_method("accept_pickup"), "ShCharacter3D must not expose game accept_pickup method")
	_check(player.chibi.snapshot().grounded, "ChibiPlayer should ground without any game adapters or WorldSession")

	var read_view := ChibiActorReadView.new(player.chibi)
	_check(read_view.is_available(), "read view should be available while character is in tree")
	_check(read_view.is_grounded(), "read view should report grounded")
	_check(not read_view.has_active_water(), "read view should report no active water when water provider is absent")

	root.queue_free()
	await process_frame
	await process_frame
	_check(read_view != null and not read_view.is_available(), "read view should become unavailable after scene free")


func _test_pickup_carry_and_world_events() -> void:
	var root := _build_test_floor()
	var player := CHIBI_PLAYER_SCENE.instantiate() as ChibiPlayer
	player.capture_pointer_on_ready = false
	root.add_child(player)
	var session := LivingWorld.open(root, &"test_adapters_pickup", player.chibi, false)
	var events := WorldEventsService.events_of(session)
	var announced: Array[Dictionary] = []
	events.item_picked_up.connect(func(actor: StringName, item_id: StringName, count: int, pos: Vector3) -> void:
		announced.append({"actor": actor, "item_id": item_id, "count": count, "pos": pos})
	)

	var pickup := STRAWBERRY_PICKUP_SCENE.instantiate() as PickupItem
	pickup.position = Vector3(0.0, 0.3, -0.5)
	root.add_child(pickup)
	pickup.bind_world_session(session)

	var pickup_adapter := ChibiPickupAdapter.new()
	root.add_child(pickup_adapter)
	_check(pickup_adapter.bind(player.chibi), "pickup adapter bind should succeed")

	var presenter := player.chibi.get_node("AnimationPresenter") as ChibiAnimationPresenter
	var carry_adapter := ChibiCarryAdapter.new()
	root.add_child(carry_adapter)
	_check(carry_adapter.bind(player.chibi, presenter, pickup_adapter.inventory, pickup_adapter.hotbar), "carry adapter bind should succeed")

	await _step_ticks(10)
	_check(pickup_adapter.find_nearest_reachable_pickup() == pickup, "pickup adapter should find reachable strawberry")

	var accepted := pickup_adapter.try_pickup_nearest()
	_check(accepted == 1, "first pickup attempt should accept 1 strawberry, got %d" % accepted)
	_check(pickup_adapter.try_pickup_nearest() == 0, "second pickup attempt must not duplicate pickup")
	_check(pickup_adapter.inventory.get_quantity(&"strawberry") == 1, "inventory should hold 1 strawberry")
	_check(pickup_adapter.hotbar.selected_item_id == &"strawberry", "hotbar should auto-slot strawberry")
	_check(announced.size() == 1, "WorldEvents should receive exactly 1 item_picked_up announcement, got %d" % announced.size())

	await process_frame
	_check(carry_adapter.is_carrying_visible_item(), "carry adapter should show carried item while grounded")

	# Full pack rejection must leave pickup intact and emit zero world announcements.
	pickup_adapter.inventory.max_slots = 1
	var berry_def := pickup_adapter.inventory.get_definition(&"strawberry")
	pickup_adapter.inventory.try_add(berry_def, berry_def.max_stack - 1)
	var blocked_pickup := STRAWBERRY_PICKUP_SCENE.instantiate() as PickupItem
	blocked_pickup.position = Vector3(0.2, 0.3, -0.5)
	root.add_child(blocked_pickup)
	blocked_pickup.bind_world_session(session)
	var rejections: Array[String] = []
	pickup_adapter.pickup_rejected.connect(func(reason: String) -> void: rejections.append(reason))
	await _step_ticks(2)
	_check(pickup_adapter.try_pickup_nearest() == 0, "full pack should reject pickup")
	_check(rejections.size() == 1, "full pack should emit pickup_rejected once")
	_check(announced.size() == 1, "rejected pickup must not announce on WorldEvents")
	_check(is_instance_valid(blocked_pickup) and blocked_pickup.remaining_count == 1, "rejected pickup must remain in world")

	carry_adapter.unbind()
	pickup_adapter.unbind()
	root.queue_free()
	await process_frame
	await process_frame


func _test_wind_adapter() -> void:
	var root := _build_test_floor()
	var player := CHIBI_PLAYER_SCENE.instantiate() as ChibiPlayer
	player.capture_pointer_on_ready = false
	root.add_child(player)
	var presenter := player.chibi.get_node("AnimationPresenter") as ChibiAnimationPresenter

	var wind_field := TestWindField.new()
	root.add_child(wind_field)

	var wind_adapter := ChibiWindAdapter.new()
	root.add_child(wind_adapter)
	_check(wind_adapter.bind(player.chibi, presenter, wind_field), "wind adapter bind should succeed")

	await _step_ticks(12)
	var start_x := player.chibi.global_position.x
	await _step_ticks(25)
	_check(wind_adapter.is_inside_wind_field(), "wind adapter should detect character inside wind field")
	_check(presenter.wind_velocity.x > 2.5, "presenter should receive wind_velocity from wind adapter")
	_check(player.chibi.global_position.x - start_x > 0.25, "character should drift with wind field")

	wind_field.active = false
	await _step_ticks(4)
	_check(not wind_adapter.is_inside_wind_field(), "wind adapter should detect leaving wind field")
	_check(player.chibi.get_external_drift_velocity().is_zero_approx(), "leaving wind field should clear drift")
	_check(presenter.wind_velocity.is_zero_approx(), "leaving wind field should clear presenter wind_velocity")

	wind_field.active = true
	await _step_ticks(4)
	wind_adapter.unbind()
	_check(player.chibi.get_external_drift_velocity().is_zero_approx(), "unbind should clear drift")
	_check(presenter.wind_velocity.is_zero_approx(), "unbind should clear presenter wind_velocity")

	root.queue_free()
	await process_frame
	await process_frame


func _test_repeated_gym_mounts() -> void:
	for mount_index in 2:
		var gym := GYM_SCENE.instantiate()
		var session: Node
		self.root.add_child(gym)
		await _step_ticks(6)
		session = gym.get_node("AdaptiveSession")
		_check(gym.get("world_session") != null, "mount %d should open LivingWorld session" % mount_index)
		_check(session.get("pickup_adapter") != null and session.get("pickup_adapter").is_bound(), "mount %d should bind pickup adapter" % mount_index)
		_check(session.get("carry_adapter") != null and session.get("carry_adapter").is_bound(), "mount %d should bind carry adapter" % mount_index)
		_check(session.get("wind_adapter") != null and session.get("wind_adapter").is_bound(), "mount %d should bind wind adapter" % mount_index)
		var read_view: ChibiActorReadView = session.call("get_actor_read_view")
		_check(read_view != null and read_view.is_available(), "mount %d should expose live read view" % mount_index)
		gym.queue_free()
		await process_frame
		await process_frame
		_check(read_view != null and not read_view.is_available(), "mount %d read view should clear after scene unload" % mount_index)


func _build_test_floor() -> Node3D:
	var root := Node3D.new()
	self.root.add_child(root)
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(24.0, 1.0, 24.0)
	shape.shape = box
	floor_body.add_child(shape)
	floor_body.position = Vector3(0.0, -0.5, 0.0)
	root.add_child(floor_body)
	return root


func _step_ticks(count: int) -> void:
	for _i in count:
		await physics_frame


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
