extends "res://tests/sandboxed_test.gd"
## Exercise the comparison gym with repeatable desktop and touch inputs.

const GYM := preload("res://levels/rooftop_gym/rooftop_gym_new_chibi.tscn")
const PLAYER := preload("res://features/character/chibi_player.tscn")
const WaterAdapter := preload("res://features/character_adapters/chibi_water_adapter.gd")

var _failures: Array[String] = []


class FlowingWater extends WaterBody3D:
	func get_current_at(_point: Vector3) -> Vector3:
		return Vector3(0.9, 0.0, 0.0)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _test_gym_swim()
	await _test_current_and_collision()
	if _failures.is_empty():
		print("PASS Chibi water adapter")
		quit(0)
	else:
		for failure in _failures:
			printerr("FAIL ", failure)
		quit(1)


func _test_gym_swim() -> void:
	var gym := GYM.instantiate()
	root.add_child(gym)
	await _ticks(12)
	var player := gym.get("player") as ChibiPlayer
	var pool := gym.get_node("Zone5_SlopedSwimPool") as ChibiPool
	var water := gym.get("water_adapter") as WaterAdapter
	if player == null or pool == null or water == null:
		_check(false, "Gym exposes its player, pool and water adapter")
		gym.queue_free()
		return
	var presenter := player.chibi.get_node("AnimationPresenter") as ChibiAnimationPresenter
	var gear := presenter.dive_gear
	_check(gear != null, "Comparison rig has reusable dive gear")
	var goggles := gear.get("_goggles") as MeshInstance3D if gear != null else null
	var mask := gear.get("_mask") as MeshInstance3D if gear != null else null
	var snorkel := gear.get("_snorkel") as MeshInstance3D if gear != null else null
	var strap_material := gear.get("_strap_material") as BaseMaterial3D if gear != null else null
	var dry_position := goggles.position if goggles != null else Vector3.ZERO
	var dry_color := strap_material.albedo_color if strap_material != null else Color.WHITE
	# The pool's local +X points along world -Z. Start on the shallow slope.
	player._camera_yaw = 0.0
	player.travel_to(Transform3D(Basis.IDENTITY, pool.to_global(Vector3(6.2, 0.65, 0.0))))
	await _ticks(12)
	var state := water.get_water_state()
	_check(state.get("in_water", false) and not state.get("swimming", false), "Shallow slope wades")
	if gear != null:
		_check(gear.progress < 0.05, "Goggles remain on forehead while wading")
	player.set_touch_move(Vector2(0.0, -1.0))
	var entered := false
	for _i in 130:
		await physics_frame
		if water.get_water_state().get("swimming", false):
			entered = true
			break
	_check(entered, "Walking down the slope enters swimming")
	player.set_touch_move(Vector2.ZERO)
	await _ticks(25)
	if gear != null:
		_check(gear.progress > 0.0 and gear.progress < 1.0 and gear.gesture_weight > 0.0, "Hands gesture during gear deployment")
		_check(goggles != null and goggles.position.y < dry_position.y, "Goggles move down from the forehead during deployment")
		_check(presenter.pose_receiver.has_active_or_releasing_pose(ShSupportTarget.SLOT_LEFT_HAND)
			and presenter.pose_receiver.has_active_or_releasing_pose(ShSupportTarget.SLOT_RIGHT_HAND), "Both hands follow the moving goggles")
	await _ticks(30)
	_check(water.get_water_state().get("swimming", false), "Released movement floats in the basin")
	if gear != null:
		_check(gear.progress > 0.98 and gear.mouthpiece_weight > 0.98, "Snorkel deploys on swim entry before diving")
		_check(not presenter.pose_modifier.foot_ik_enabled, "Foot planting is suspended while swimming")
		_check(player.chibi.find_children("ChibiDiveGear", "Node3D", true, false).size() == 1, "Swimming reuses one gear assembly")
		_check(mask != null and mask.visible and mask.position.y < dry_position.y and snorkel != null and snorkel.visible,
			"Mask covers the eyes and snorkel is visible at the surface")
	var surface_y := pool.water_body.get_surface_height()
	var surface_feet := player.chibi.global_position.y
	player.set_touch_actions(false, true)
	await _ticks(23)
	var submerged_y := player.chibi.global_position.y
	_check(submerged_y < surface_feet - 0.18, "Held touch Slide dives below the surface")
	if gear != null:
		_check(gear.progress > 0.98, "Gear stays fitted during a dive")
	player.set_touch_actions(true, false)
	await _ticks(60)
	_check(player.chibi.global_position.y > submerged_y + 0.18 and water.get_water_state().get("swimming", false), "Held touch Jump rises in open water")
	_check(player.chibi.global_position.y < surface_y + 0.2, "Rising floats near the surface")
	player.set_touch_actions(false, false)
	# Desktop uses the same held actions.
	Input.action_press(&"slide_roll")
	await _ticks(20)
	var keyboard_dive_y := player.chibi.global_position.y
	Input.action_release(&"slide_roll")
	Input.action_press(&"jump")
	await _ticks(45)
	Input.action_release(&"jump")
	_check(player.chibi.global_position.y > keyboard_dive_y + 0.15, "Desktop Slide and Jump dive and rise")
	# Walk back up the entry slope and check the gear reverses.
	player.set_touch_move(Vector2(0.0, 1.0))
	var exited := false
	for _i in 220:
		await physics_frame
		if not water.get_water_state().get("swimming", false):
			exited = true
			break
	_check(exited, "Swimming toward the shallow bank returns to walking")
	await _ticks(100)
	player.set_touch_move(Vector2.ZERO)
	await _ticks(55)
	if gear != null:
		_check(gear.progress < 0.05, "Gear retracts on the bank")
		_check(presenter.pose_modifier.foot_ik_enabled, "Foot planting resumes on the bank")
		_check(goggles != null and goggles.position.is_equal_approx(dry_position) and strap_material != null
			and strap_material.albedo_color.is_equal_approx(dry_color), "Goggles and strap return to the dry pose and colour")
	# Interrupt an entry with reset, then swim again.
	var deep := pool.to_global(Vector3(15.0, 0.4, 0.0))
	player.travel_to(Transform3D(Basis.IDENTITY, deep))
	await _ticks(12)
	_check(water.get_water_state().get("swimming", false), "A second entry starts swimming")
	gym.call("reset_player")
	await _ticks(5)
	_check(not water.get_water_state().get("swimming", false) and water.get_active_water() == null, "Reset clears swimming and active water")
	if gear != null:
		_check(gear.progress < 0.05, "Reset restores dry gear")
		gear.advance(0.25, "PoolSwim", 1.2)
		var partial := gear.progress
		gear.advance(0.08, "Locomotion", 0.0)
		_check(gear.progress > 0.0 and gear.progress < partial, "Interrupted gear deployment reverses smoothly")
		gear.reset()
	player.travel_to(Transform3D(Basis.IDENTITY, deep))
	await _ticks(12)
	_check(water.get_water_state().get("swimming", false), "Swimming works after reset")
	player.reset_player()
	await _ticks(55)
	_check(not water.get_water_state().get("swimming", false) and water.get_active_water() == null, "Direct player travel clears swimming")
	if gear != null:
		_check(gear.progress < 0.05, "Direct player travel restores dry gear")
	player.travel_to(Transform3D(Basis.IDENTITY, deep))
	await _ticks(12)
	var character := player.chibi
	gym.queue_free()
	await _ticks(3)
	_check(not is_instance_valid(character), "Gym and swimming character unload together")


func _test_current_and_collision() -> void:
	var fixture := Node3D.new()
	root.add_child(fixture)
	_add_box(fixture, Vector3(0.0, -1.5, 0.0), Vector3(16.0, 1.0, 16.0))
	_add_box(fixture, Vector3(2.0, 0.0, 0.0), Vector3(0.5, 5.0, 8.0))
	var body := FlowingWater.new()
	body.position.y = 0.5
	body.max_depth = 1.5
	body.outline = PackedVector2Array([Vector2(-7,-7), Vector2(7,-7), Vector2(7,7), Vector2(-7,7)])
	fixture.add_child(body)
	var player := PLAYER.instantiate() as ChibiPlayer
	player.capture_pointer_on_ready = false
	fixture.add_child(player)
	var water := WaterAdapter.new()
	fixture.add_child(water)
	water.bind(player.chibi, player.chibi.get_node("AnimationPresenter") as ChibiAnimationPresenter, player)
	player.travel_to(Transform3D(Basis.IDENTITY, Vector3(0.0, -0.55, 0.0)))
	await _ticks(30)
	_check(water.get_water_state().get("swimming", false) and player.chibi.global_position.x > 0.2, "Current carries an idle swimmer")
	await _ticks(140)
	_check(player.chibi.global_position.x < 1.76, "Current is collision-resolved against the wall")
	water.unbind()
	_check(water.get_active_water() == null and not player.chibi.is_external_control_active(), "Unbind releases water control")
	# An authored station can retain external control while overlapping water.
	_check(player.chibi.begin_external_control(), "Station acquires external control")
	water.bind(player.chibi, null, player, func() -> bool: return true)
	await _ticks(5)
	_check(player.chibi.is_external_control_active() and not water.get_water_state().get("swimming", false), "Water yields to an active station")
	water.unbind()
	_check(player.chibi.is_external_control_active(), "Water unbind preserves station control")
	player.chibi.end_external_control()
	fixture.queue_free()
	await _ticks(3)


func _add_box(parent: Node3D, pos: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collision.shape = box
	body.add_child(collision)
	parent.add_child(body)


func _ticks(count: int) -> void:
	for _i in count:
		await physics_frame


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
