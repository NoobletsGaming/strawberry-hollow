extends "res://tests/sandboxed_test.gd"

## Verification for ParkourStationInteractor Climb Tower MVP support:
## 1. Bare ShCharacter3D + ParkourStationInteractor + features/stations/climb_tower/climb_tower.tscn
##    (pose_receiver == null, no levels/rooftop_gym/ dependency):
##    - ParkourClimbCapability auto-registers with ParkourStationRegistry
##    - Grounded approach mounts the south face into ClimbTower mode
##    - W alone does NOT move/jump up ledges (no vertical movement without Space)
##    - W + Space climbs up ledges and tops out onto the 8 m roof deck
##    - S + Space steps 1 ledge down while staying mounted on the tower
##    - A/D shuffles side-to-side along a ledge and stops at edge; Space leaps to next ledge & wraps corners
##    - Slide and reset_to() release cleanly back to locomotion
## 2. Full rooftop_gym_new_chibi.tscn integration:
##    - New Chibi mounts ClimbTower upright (not upside-down SlothHang) with live #129 ShPoseReceiver hand locks
##    - ShTraversalController yields while climbing
##    - Slide releases cleanly and clears station pose tokens

const BARE_CHARACTER_SCENE := preload("res://addons/sh_character/sh_character_3d.tscn")
const CLIMB_TOWER_SCENE := preload("res://features/stations/climb_tower/climb_tower.tscn")
const NEW_CHIBI_GYM_SCENE := preload("res://levels/rooftop_gym/rooftop_gym_new_chibi.tscn")
const InteractorScript := preload("res://features/stations/interactor/parkour_station_interactor.gd")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _run_bare_character_suite()
	await _run_rooftop_gym_suite()
	print("=== CHIBI STATION CLIMB TOWER: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: %s" % label)


func _ticks(count: int) -> void:
	for _i in count:
		await physics_frame


func _mount_south_face(character: ShCharacter3D, interactor: ParkourStationInteractor) -> bool:
	for _i in 45:
		character.set_intent(Vector3(0.0, 0.0, 1.0), false)
		await _ticks(1)
		if interactor.get_movement_mode() == &"ClimbTower":
			character.set_intent(Vector3.ZERO, false)
			await _ticks(16)
			return true
	character.set_intent(Vector3.ZERO, false)
	return false


func _run_bare_character_suite() -> void:
	var fixture := Node3D.new()
	fixture.name = "BareClimbTowerFixture"
	root.add_child(fixture)
	current_scene = fixture

	var floor_body := StaticBody3D.new()
	floor_body.name = "Floor"
	floor_body.collision_layer = 1
	var floor_col := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(36.0, 1.0, 36.0)
	floor_col.shape = floor_box
	floor_col.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(floor_col)
	fixture.add_child(floor_body)

	var tower := CLIMB_TOWER_SCENE.instantiate() as Node3D
	tower.name = "ClimbTower"
	fixture.add_child(tower)

	var character := BARE_CHARACTER_SCENE.instantiate() as ShCharacter3D
	character.name = "Chibi"
	character.position = Vector3(0.0, 0.05, -3.15)
	fixture.add_child(character)

	var interactor: ParkourStationInteractor = InteractorScript.new()
	interactor.name = "StationInteractor"
	interactor.character_path = NodePath("../Chibi")
	interactor.set_pose_receiver(null)
	fixture.add_child(interactor)

	await _ticks(6)

	var registry := ParkourStationRegistry.get_for_scene(fixture)
	_check(
		registry != null and not registry.get_climb_tower_capabilities().is_empty(),
		"Standalone ClimbTower auto-registers ParkourClimbCapability without rooftop_gym"
	)

	# 1. Mount south face on forward approach (+Z toward tower at origin).
	var mounted := await _mount_south_face(character, interactor)
	_check(
		mounted and interactor.has_active_station() and character.is_external_control_active(),
		"Bare ShCharacter3D mounts ClimbTower south face into ClimbTower mode"
	)

	# 2. Holding W alone without Space must NOT climb or jump up ledges.
	var held_y := character.global_position.y
	for _i in 35:
		character.set_intent(Vector3(0.0, 0.0, 1.0), false)
		await _ticks(1)
	character.set_intent(Vector3.ZERO, false)
	_check(
		absf(character.global_position.y - held_y) < 0.08 and interactor.has_active_station(),
		"Holding W alone without Space does not climb or jump up ledges (delta=%.3f m)" % absf(character.global_position.y - held_y)
	)

	# 3. Slide releases cleanly back to locomotion.
	character.set_intent(Vector3.ZERO, false, true)
	await _ticks(3)
	character.set_intent(Vector3.ZERO, false, false)
	await _ticks(8)
	_check(
		not interactor.has_active_station() and not character.is_external_control_active(),
		"Slide releases ClimbTower cleanly back to normal locomotion"
	)

	# 4. Re-mount, climb up with W + Space, then step 1 ledge down with S + Space.
	character.reset_to(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.05, -3.15)))
	await _ticks(4)
	mounted = await _mount_south_face(character, interactor)
	_check(mounted, "Bare ShCharacter3D re-mounts ClimbTower after reset")

	# Climb 3 ledges up with explicit W + Space presses.
	for _step in 3:
		character.set_intent(Vector3(0.0, 0.0, 1.0), true, false)
		await _ticks(2)
		character.set_intent(Vector3(0.0, 0.0, 1.0), false, false)
		await _ticks(34)
	character.set_intent(Vector3.ZERO, false)
	await _ticks(6)
	var elevated_y := character.global_position.y
	_check(
		elevated_y > held_y + 1.0 and interactor.has_active_station(),
		"Explicit W + Space presses climb up ledges (from=%.2f m to=%.2f m)" % [held_y, elevated_y]
	)

	# Press S + Space to step 1 ledge down while remaining on the tower.
	character.set_intent(Vector3(0.0, 0.0, -1.0), true, false)
	await _ticks(2)
	character.set_intent(Vector3(0.0, 0.0, -1.0), false, false)
	await _ticks(36)
	character.set_intent(Vector3.ZERO, false)
	await _ticks(6)
	var after_down_y := character.global_position.y
	_check(
		interactor.has_active_station() and after_down_y < elevated_y - 0.15 and after_down_y > elevated_y - 1.5,
		"S + Space steps 1 ledge down while staying mounted (from=%.2f m to=%.2f m)" % [elevated_y, after_down_y]
	)

	# 5. Continue W + Space to summit top-out.
	var max_y := after_down_y
	var topped_out := false
	for step in 900:
		var pulse_jump := (step % 22) == 0
		character.set_intent(Vector3(0.0, 0.0, 1.0), pulse_jump, false)
		await _ticks(1)
		max_y = maxf(max_y, character.global_position.y)
		if not interactor.has_active_station() and character.global_position.y >= 7.7:
			topped_out = true
			break
	character.set_intent(Vector3.ZERO, false)
	await _ticks(4)
	_check(
		topped_out and character.global_position.y >= 7.7,
		"Continuing W + Space tops out onto the 8 m ClimbTower roof deck (y=%.2f m)" % character.global_position.y
	)

	# 6. Re-mount, shuffle side-to-side with A/D, stop at edge, then Space jumps & wraps corner.
	character.reset_to(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.05, -3.15)))
	await _ticks(4)
	mounted = await _mount_south_face(character, interactor)
	var initial_normal: Vector3 = interactor.get_wall_climb_motion().frame.z
	var start_x := character.global_position.x
	for _i in 40:
		var wall_right: Vector3 = interactor.get_wall_climb_motion().frame.x
		character.set_intent(wall_right, false, false)
		await _ticks(1)
	var shuffled_dist := absf(character.global_position.x - start_x)
	_check(
		shuffled_dist > 0.08 and interactor.has_active_station(),
		"Holding D shuffles sideways along the ledge (moved=%.2f m)" % shuffled_dist
	)
	var turned_corner := false
	var jump_was_down := false
	for step in 720:
		if not interactor.has_active_station():
			break
		var mode := interactor.get_wall_climb_motion()
		var wall_right: Vector3 = mode.frame.x
		var want_jump: bool = (mode.has_pending_lateral_gap() or (mode.phase == 2 and (step % 16) == 0)) and not jump_was_down
		character.set_intent(wall_right, want_jump, false)
		jump_was_down = want_jump
		await _ticks(1)
		var cur_normal: Vector3 = mode.frame.z
		if initial_normal.dot(cur_normal) < 0.25:
			turned_corner = true
			break
	character.set_intent(Vector3.ZERO, false)
	_check(
		turned_corner and interactor.has_active_station(),
		"Lateral shuffle + Space at ledge edge jumps across gaps and wraps a ClimbTower corner"
	)

	# 7. reset_to() releases active climb cleanly.
	character.reset_to(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.05, -5.0)))
	await _ticks(4)
	_check(
		not interactor.has_active_station() and not character.is_external_control_active(),
		"reset_to() cleanly releases active ClimbTower state"
	)

	fixture.queue_free()
	await _ticks(4)


func _run_rooftop_gym_suite() -> void:
	var gym := NEW_CHIBI_GYM_SCENE.instantiate() as Node3D
	root.add_child(gym)
	current_scene = gym
	await _ticks(10)

	var player := gym.get_node_or_null("Player") as ChibiPlayer
	var character := gym.get_node_or_null("Player/Chibi") as ShCharacter3D
	var interactor := gym.get_node_or_null("Player/StationInteractor") as ParkourStationInteractor
	var tower := gym.get_node_or_null("ClimbTower") as Node3D
	var traversal := gym.get_node_or_null("Player/Chibi/TraversalController")
	var presenter := gym.get_node_or_null("Player/Chibi/AnimationPresenter") as ChibiAnimationPresenter
	_check(
		player != null and character != null and interactor != null and tower != null,
		"Rooftop Gym (New Chibi) exposes Player, Chibi, StationInteractor, and shared ClimbTower"
	)
	if player == null or character == null or interactor == null or tower == null:
		gym.queue_free()
		await _ticks(4)
		return

	player.set_controls_enabled(false)
	var approach_pos := tower.global_position + Vector3(0.0, 0.05, -3.15)
	character.reset_to(Transform3D(Basis.IDENTITY, approach_pos))
	await _ticks(6)

	var mounted := await _mount_south_face(character, interactor)
	_check(
		mounted and interactor.has_active_station(),
		"New Chibi in rooftop_gym_new_chibi.tscn mounts shared ClimbTower"
	)
	_check(
		traversal == null or not traversal.is_traversal_active(),
		"ShTraversalController yields priority while New Chibi climbs ClimbTower"
	)
	_check(
		presenter == null or presenter._requested_state != &"SlothHang",
		"New Chibi stays upright while climbing ClimbTower (not upside-down SlothHang)"
	)

	var receiver := interactor.get_pose_receiver()
	var has_hand_lock := receiver != null and (
		receiver.slot_token(ShSupportTarget.SLOT_LEFT_HAND) > 0
		or receiver.slot_token(ShSupportTarget.SLOT_RIGHT_HAND) > 0
	)
	_check(
		has_hand_lock,
		"Live #129 ShPoseReceiver acquires Source.STATION hand lock while climbing ClimbTower"
	)

	# Slide releases and clears pose tokens.
	character.set_intent(Vector3.ZERO, false, true)
	await _ticks(3)
	character.set_intent(Vector3.ZERO, false, false)
	await _ticks(6)
	var locks_cleared := receiver == null or (
		receiver.slot_token(ShSupportTarget.SLOT_LEFT_HAND) == 0
		and receiver.slot_token(ShSupportTarget.SLOT_RIGHT_HAND) == 0
	)
	_check(
		not interactor.has_active_station() and locks_cleared,
		"Slide exits ClimbTower in rooftop_gym_new_chibi.tscn and releases ShPoseReceiver hand locks"
	)

	gym.queue_free()
	await _ticks(4)
