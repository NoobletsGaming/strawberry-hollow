extends "res://tests/sandboxed_test.gd"
## A continuous walk from the playing field to the first butterfly.
## Stage the earlier departure once. All later movement goes through the stick.

const OPEN := preload("res://levels/act_i/opening.tscn")
var scene
var player: ChibiPlayer
var dt := 1.0 / 60.0
var ticks := 0
var failures := 0
var impact := -10000
var settled := 0
var first_contact := Vector3.ZERO
var checked_roll := false
var reached := {}

func _initialize() -> void:
	call_deferred("_run")

func _check(ok:bool, message:String) -> bool:
	if not ok:
		failures += 1
		push_error("FAIL: " + message)
	else:
		print("PASS: ", message)
	return ok

func _observe(_tag:String) -> void:
	pass

func _step(t:float) -> void:
	while t > .00001:
		var delta := minf(.05,t)
		scene.advance(delta)
		t -= delta

func _run() -> void:
	dt = 1.0 / Engine.physics_ticks_per_second
	scene = OPEN.instantiate()
	scene.automatic = false
	root.add_child(scene)
	current_scene = scene
	scene.trip.disable()
	_step(.50)
	if DisplayServer.get_name() != "headless":
		for tick in 2600:
			if scene._woodland != null and not scene._woodland.building:
				break
			await process_frame
		_check(scene._woodland != null and not scene._woodland.building, "Woodland ready before departure")
	scene._on_ride_finished()
	_step(7.1)
	scene._change_phase(&"departed")
	scene._enable_runner()
	scene.gear.pick(&"trainers")
	scene.gear.pick(&"scarf")
	scene.gear.advance(4.29,scene.player_position())
	player = scene.adaptive_actor.player
	scene.set_player_position(Vector3(29,.14,5))
	_face(-PI*.5)
	for i in 30:
		await _tick()
	if _check(player._controls_enabled, "After leaving the cottage Chibi can move"):
		await _walk()
	player.set_touch_move(Vector2.ZERO)
	scene.queue_free()
	await scene.tree_exited
	for tick in 3:
		await process_frame
	print("PITCH WALK ", "PASS" if failures==0 else "FAIL", " ticks=",ticks," failures=",failures)
	quit(1 if failures else 0)

func _face(yaw:float) -> void:
	player.orient_camera_to(Transform3D(Basis(Vector3.UP,yaw),Vector3.ZERO))

func _tick() -> void:
	await physics_frame
	scene.advance(dt)
	ticks += 1
	var field = scene.trail
	var ball = field.ball_motion
	if ball.kick_count > 0 and impact < 0:
		impact = ticks
		first_contact = ball.position
		print("CONTACT ",ticks," feet=",scene.player_position()," toes=",ball._previous," ball=",ball.position," side=",ball.swing_side," velocity=",ball.velocity)
		await _observe("contact")
	elif ticks == impact + roundi(.1/dt):
		await _observe("follow-through")
	elif ticks == impact + roundi(.3/dt):
		checked_roll = _check(first_contact.distance_to(ball.position) > .24 and not ball.orientation.is_equal_approx(Basis.IDENTITY), "The ball rolls away after contact")
		await _observe("roll")
	if field.inviting:
		if field._invite_time > .94 and field._invite_time < 2.0:
			settled += 1
		for mark in [[.12,"turn"],[1.30,"on-nose"],[2.31,"lifting"],[2.46,"reach"],[2.65,"pointing"],[2.91,"perch"]]:
			if field._invite_time >= mark[0] and not reached.has(mark[1]):
				reached[mark[1]] = true
				await _observe(mark[1])

func _walk_to(goal:Vector2, tag:String, strength:=.88) -> bool:
	var prior:Vector3 = scene.player_position()
	for i in ceili(13./dt):
		var feet: Vector3 = scene.player_position()
		if i % 85 == 84 and not scene.trail.inviting and not scene.trail.invited:
			if feet.distance_to(prior) < .04:
				break
			prior = feet
		var line := Vector3(goal.x-feet.x,0.,goal.y-feet.z)
		if line.length() < .12:
			player.set_touch_move(Vector2.ZERO)
			for wait_tick in ceili(.22/dt):
				await _tick()
			await _observe(tag)
			return _check(absf(scene.player_position().y)<.25, "Walk to "+tag+" feet="+str(scene.player_position()))
		var move := line.normalized().rotated(Vector3.UP,-player._camera_yaw)
		player.set_touch_move(Vector2(move.x,move.z)*clampf(line.length()*1.52,.32,strength))
		await _tick()
	return _check(false, "Blocked on the walk to "+tag+" at "+str(scene.player_position()))

func _walk() -> void:
	var field = scene.trail
	await _observe("start")
	_check(not field.can_brush(Vector3(42.,0.,3.8)) and field.can_brush(Vector3(39.,0.,3.8)),
		"Brush the rail is available only where the rail runs")
	if not await _walk_to(Vector2(42.,5.), "turn-in"):
		return
	_face(0.)
	if not await _walk_to(Vector2(42.,2.98), "open-gate"):
		return
	_check(field.ball_motion.kick_count==0, "The ball waits until Chibi reaches it")
	if not await _walk_to(Vector2(42.,-.68), "on-pitch",.74):
		return
	_check(impact > 0 and checked_roll, "A natural stride through the centre of the ball connects")
	_face(PI)
	if not await _walk_to(Vector2(42.,5.), "through-gate"):
		return
	_face(-PI*.5)
	if not await _walk_to(Vector2(60.15,5.), "flowering-tree"):
		return
	_check(not field.invited and not field.inviting, "The butterfly waits for Chibi")
	if not await _walk_to(Vector2(65.44,5.), "far-path"):
		return
	_check(field.invited and field.invitation_count == 1 and settled*dt > .91, "The butterfly alights once before leading her on")
	_check(player._controls_enabled and scene.phase==&"departed", "Movement returns on the path")
