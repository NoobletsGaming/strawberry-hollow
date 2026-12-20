extends "res://tests/sandboxed_test.gd"
## Check the canonical Gym's local player through repeatable movement inputs.

const GYM := preload("res://levels/rooftop_gym/rooftop_parkour_gym.tscn")
var _failed := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> void:
	if not condition:
		_failed += 1
		printerr("FAIL ", message)

func _ticks(count: int) -> void:
	for _tick in count:
		await physics_frame

func _run() -> void:
	var gym := GYM.instantiate()
	root.add_child(gym)
	await _ticks(10)
	var player := gym.get_node_or_null("Player") as ChibiPlayer
	if player == null:
		_check(false, "Gym exposes the Adaptive player")
		quit(1)
		return
	player.travel_to(Transform3D(Basis.IDENTITY, Vector3(4.0, 0.15, 21.0)))
	await _ticks(10)
	var start := player.chibi.global_position
	player.set_touch_move(Vector2.UP)
	await _ticks(25)
	_check(player.chibi.snapshot().speed > 2.0 and player.chibi.global_position.distance_to(start) > 0.7,
		"Forward touch input moves the player across the deck")
	player.set_touch_actions(true, false)
	var jumped := false
	for _tick in 30:
		await physics_frame
		jumped = jumped or player.chibi.snapshot().just_jumped or player.chibi.velocity.y > 1.0
	player.set_touch_actions(false, false)
	_check(jumped, "Jump launches the moving player")
	await _ticks(60)
	player.set_touch_actions(false, true)
	var slid := false
	for _tick in 32:
		await physics_frame
		var state := player.chibi.snapshot()
		slid = slid or state.sliding or state.rolling
	player.set_touch_actions(false, false)
	player.set_touch_move(Vector2.ZERO)
	_check(slid, "Slide or roll responds to the moving player's action")
	player.reset_player()
	await _ticks(5)
	_check(player.chibi.snapshot().speed < 0.15, "Reset clears movement")
	gym.queue_free()
	print("Gym movement failures: ", _failed)
	quit(1 if _failed else 0)
