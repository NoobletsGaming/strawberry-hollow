extends "res://tests/sandboxed_test.gd"

## New Chibi climbs the Rooftop Climb Tower as a climb-wall station (#286) in the
## New Chibi gym: she catches a hold from a jump, shimmies and stops at its end,
## leaps sideways to the next hold, hops up to the roof and climbs out, and hops
## down or lets go. Hands lock onto the lips, feet brace below, and every move is
## smooth. Her general ledge traversal leaves the tower to the station.

const NEW_CHIBI_GYM_SCENE := preload("res://levels/rooftop_gym/rooftop_gym_new_chibi.tscn")
const InteractorScript := preload("res://features/stations/core/chibi_station_interactor.gd")
## +Z face of the tower (side 2): Chibi faces -Z there, so her right is +X.
const FACE := 2
const MAX_STEP := 0.09
const MAX_IK_ERROR_CM := 3.0

var _gym: Node3D
var _player: ChibiPlayer
var _interactor: InteractorScript
var _climb: ParkourClimbBehavior
var _receiver: ShPoseReceiver
var _traversal: ShTraversalController
var _tower: Node3D
var _wall: ParkourClimbWallCapability
var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_gym = NEW_CHIBI_GYM_SCENE.instantiate() as Node3D
	root.add_child(_gym)
	current_scene = _gym
	await _ticks(8)
	_player = _gym.get_node_or_null("Player") as ChibiPlayer
	_interactor = _gym.get_node_or_null("Player/StationInteractor") as InteractorScript
	_tower = _gym.get_node_or_null("ClimbTower") as Node3D
	_wall = _tower.get_node_or_null("ClimbWall") as ParkourClimbWallCapability if _tower != null else null
	if _player != null:
		var presenter := _player.chibi.get_node_or_null("AnimationPresenter") as ChibiAnimationPresenter
		_receiver = presenter.pose_receiver if presenter != null else null
		_traversal = _player.chibi.get_node_or_null("TraversalController") as ShTraversalController
	_climb = _interactor.climb_behavior if _interactor != null else null
	_check(_player != null and _interactor != null and _climb != null and _wall != null
		and _receiver != null and _traversal != null,
		"the New Chibi gym wires the Climb Tower as a climb-wall station for New Chibi")
	if _wall == null or _climb == null or _receiver == null:
		_finish()
		return
	_check(_wall.get_holds().size() > 100 and _wall.hold_named("RoofLip_Side_%d" % FACE) != null
		and _wall.hold_named("RoofLip_Side_%d" % FACE).top_out,
		"every tower hold and the four roof lips are registered (%d holds)" % _wall.get_holds().size())

	await _check_catch_from_jump()
	await _check_shimmy_stops_at_end()
	await _check_side_leap()
	await _check_climb_to_roof()
	await _check_hop_down_and_let_go()
	_finish()


func _finish() -> void:
	_release()
	print("=== CHIBI CLIMB WALL: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


# --- Checks -------------------------------------------------------------------

func _check_catch_from_jump() -> void:
	var hold := _wall.hold_named("LedgeHold_03_Side_%d_Positive" % FACE)
	var lip := hold.point_at(hold.length() * 0.5)
	_place(lip + hold.world_normal() * 0.75 + Vector3.DOWN * lip.y)
	await _ticks(6)
	_move(-hold.world_normal())
	_player.set_touch_actions(true, false)
	await _ticks(2)
	_player.set_touch_actions(false, false)
	var caught := false
	var traversal_took_it := false
	for _tick in 90:
		await _ticks(1)
		traversal_took_it = traversal_took_it or _traversal.is_traversal_active()
		if _climb.phase == ParkourClimbBehavior.Phase.HANGING:
			caught = true
			break
	_move(Vector3.ZERO)
	_check(caught and not traversal_took_it,
		"a jump at the tower catches a hold through the station, not the general ledge hang (hold %s)"
		% (_climb.get_hold().label if caught else "none"))
	if not caught:
		return
	await _ticks(20)
	var both := _hands_locked()
	_check(both.x >= 2.0 and both.y <= MAX_IK_ERROR_CM,
		"both hands lock onto the lip (max IK error %.2f cm)" % both.y)
	var feet := 0
	for slot in ParkourClimbBehavior.FEET:
		if _receiver.slot_effective_target(slot) != null and _receiver.slot_weight(slot) > 0.05:
			feet += 1
	_check(feet >= 1, "her feet brace on the wall or a hold below (%d foot targets)" % feet)


func _check_shimmy_stops_at_end() -> void:
	if not await _hang_on("LedgeHold_03_Side_%d_Positive" % FACE):
		return
	var hold := _climb.get_hold()
	var right := (-hold.world_normal()).cross(Vector3.UP)
	_move(right)
	var largest := 0.0
	var previous := _player.chibi.global_position
	for _tick in 100:
		await _ticks(1)
		largest = maxf(largest, _player.chibi.global_position.distance_to(previous))
		previous = _player.chibi.global_position
	var resting := _player.chibi.global_position
	await _ticks(20)
	var drift := _player.chibi.global_position.distance_to(resting)
	_move(Vector3.ZERO)
	var end_along := maxf(hold.distance_of(hold.world_a()), hold.distance_of(hold.world_b()))
	var on_hold := _climb.get_hold() == hold and _climb.phase == ParkourClimbBehavior.Phase.HANGING
	var hand_ok := _climb.get_hand_grip_label(ShSupportTarget.SLOT_LEFT_HAND) == hold.label \
		and _climb.get_hand_grip_label(ShSupportTarget.SLOT_RIGHT_HAND) == hold.label
	_check(on_hold and hand_ok and drift < 0.01 and largest < MAX_STEP,
		"shimmying stops at the end of %s with both hands still on it (drift %.3f m, step %.3f m, end %.2f)"
		% [hold.label, drift, largest, end_along])


func _check_side_leap() -> void:
	if not await _hang_on("LedgeHold_03_Side_%d_Positive" % FACE):
		return
	var hold := _climb.get_hold()
	var right := (-hold.world_normal()).cross(Vector3.UP)
	_move(right)
	await _ticks(60)
	var largest := await _jump_and_follow(right)
	_move(Vector3.ZERO)
	var landed := _climb.get_hold()
	_check(_climb.phase == ParkourClimbBehavior.Phase.HANGING and landed != null and landed != hold
		and (landed.point_at(0.0) - hold.point_at(0.0)).dot(right) > 0.0 and largest < MAX_STEP,
		"Right + Jump at a hold's end leaps to the next hold and catches it (%s, step %.3f m)"
		% [landed.label if landed != null else "none", largest])


func _check_climb_to_roof() -> void:
	if not await _hang_on("LedgeHold_03_Side_%d_Positive" % FACE):
		return
	var up := -_climb.get_hold().world_normal()
	var hops := 0
	var largest := 0.0
	var climbed := false
	var grips_checked := 0
	var worst_grip := 0.0
	for _attempt in 20:
		if _climb.phase == ParkourClimbBehavior.Phase.NONE:
			climbed = _player.chibi.global_position.y > 7.9
			break
		largest = maxf(largest, await _jump_and_follow(up))
		hops += 1
		if _climb.phase == ParkourClimbBehavior.Phase.HANGING:
			await _ticks(8)
			var hands := _hands_locked()
			grips_checked += 1 if hands.x >= 2.0 else 0
			worst_grip = maxf(worst_grip, hands.y)
	await _ticks(20)
	climbed = climbed or (_climb.phase == ParkourClimbBehavior.Phase.NONE and _player.chibi.global_position.y > 7.9)
	_move(Vector3.ZERO)
	_check(climbed and _player.chibi.is_on_floor() and largest < MAX_STEP,
		"Up + Jump hops hold to hold and climbs out onto the roof (%d jumps, y %.2f, step %.3f m)"
		% [hops, _player.chibi.global_position.y, largest])
	_check(grips_checked >= hops - 1 and worst_grip <= MAX_IK_ERROR_CM,
		"after every hop both hands re-lock on the new lip (%d holds, max IK error %.2f cm)"
		% [grips_checked, worst_grip])


func _check_hop_down_and_let_go() -> void:
	if not await _hang_on("LedgeHold_05_Side_%d_Positive" % FACE):
		return
	var down := _climb.get_hold().world_normal()
	var route: Array[String] = [_climb.get_hold().label]
	var largest := 0.0
	var descending := true
	for _hop in 8:
		var above := _climb.get_hold()
		largest = maxf(largest, await _jump_and_follow(down))
		if _climb.phase == ParkourClimbBehavior.Phase.NONE:
			break
		descending = descending and _climb.get_hold() != above and _climb.get_hold().top_y() < above.top_y()
		route.append(_climb.get_hold().label)
	_check(route.size() >= 4 and descending and largest < MAX_STEP,
		"Down + Jump hops down hold by hold (%s, step %.3f m)" % [" > ".join(route), largest])
	for _tick in 60:
		await _ticks(1)
		if _player.chibi.is_on_floor():
			break
	_check(_climb.phase == ParkourClimbBehavior.Phase.NONE and _player.chibi.is_on_floor()
		and _receiver.slot_effective_target(ShSupportTarget.SLOT_LEFT_HAND) == null,
		"Down + Jump from the lowest hold lets go, lands and clears the grips")


# --- Helpers ------------------------------------------------------------------

## Put Chibi on `label` by a real airborne catch just below it.
func _hang_on(label: String) -> bool:
	_release()
	await _ticks(2)
	var hold := _wall.hold_named(label)
	var lip := hold.point_at(hold.length() * 0.5)
	_place(lip + hold.world_normal() * 0.35 + Vector3.DOWN * 1.25)
	_move(-hold.world_normal())
	var caught := false
	for _tick in 40:
		await _ticks(1)
		if _climb.phase == ParkourClimbBehavior.Phase.HANGING and _climb.get_hold() == hold:
			caught = true
			break
	_move(Vector3.ZERO)
	await _ticks(10)
	_check(caught, "Chibi catches %s for the next check" % label)
	return caught


## Press Jump with `direction` held, then follow the hop to its end.
## Returns the largest per-tick body step.
func _jump_and_follow(direction: Vector3) -> float:
	_move(direction)
	await _ticks(14)
	var previous := _player.chibi.global_position
	_player.set_touch_actions(true, false)
	await _ticks(2)
	_player.set_touch_actions(false, false)
	var largest := 0.0
	for _tick in 50:
		await _ticks(1)
		var step := _player.chibi.global_position.distance_to(previous)
		largest = maxf(largest, step)
		previous = _player.chibi.global_position
		if _climb.phase in [ParkourClimbBehavior.Phase.HANGING, ParkourClimbBehavior.Phase.NONE] and _tick > 4:
			break
	_move(Vector3.ZERO)
	await _ticks(4)
	return largest


## Whether both hands hold station targets, and the worst measured IK error in
## cm. A hand the solver has not measured yet counts as a large error.
func _hands_locked() -> Vector2:
	var held := 0.0
	var worst := 0.0
	for slot in ParkourClimbBehavior.HANDS:
		var target := _receiver.slot_effective_target(slot)
		if target != null and target.source == ShSupportTarget.Source.STATION and _receiver.slot_weight(slot) > 0.95:
			held += 1.0
			var err := _receiver.slot_error_metres(slot)
			worst = maxf(worst, err * 100.0 if err >= 0.0 else 99.0)
	return Vector2(held, worst)


func _place(feet: Vector3) -> void:
	_release()
	_player.travel_to(Transform3D(Basis.IDENTITY, feet))


func _release() -> void:
	if _interactor != null and _interactor.has_active_station():
		_interactor.release_active_station(&"test")
	if _player != null:
		_player.set_touch_move(Vector2.ZERO)
		_player.set_touch_actions(false, false)


## Hold a world direction on the touch stick, through the player's camera yaw.
func _move(world: Vector3) -> void:
	var flat := Vector3(world.x, 0.0, world.z)
	if flat.length_squared() < 0.0001:
		_player.set_touch_move(Vector2.ZERO)
		return
	var local := flat.normalized().rotated(Vector3.UP, -float(_player.get("_camera_yaw")))
	_player.set_touch_move(Vector2(local.x, local.z))


func _ticks(count: int) -> void:
	for _i in count:
		await physics_frame


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("[PASS] ", message)
	else:
		_failures += 1
		printerr("[FAIL] ", message)
