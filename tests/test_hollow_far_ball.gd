extends "res://tests/test_hollow_pitch_walk.gd"
## Approach the actual loose ball by the rail. A practice shot set up in
## front of the goal misses the overlap with the butterfly on the path.

func _walk() -> void:
	var field = scene.trail
	var play = field.kickabout
	var start: Vector3 = play.PRACTICE
	_check(play.spare.position.is_equal_approx(start), "Second ball in its original place")
	var gate: Vector3 = field.ball_motion.position
	scene.set_player_position(start + Vector3(-3.2,.085,0.))
	_face(-PI*.5)
	for i in 27:
		await _tick()
	await _observe("approach")
	if not await _walk_to(Vector2(start.x+.5,start.z),"through",.72):
		return
	_check(not field.invited and not field.inviting, "The visitor waits on the other side of the fence")
	_check(play.spare.kick_count > 0 and play.spare.position.distance_to(start) > .34,
			"A normal stride kicks the far ball at its own starting spot")
	_check(not play.spare.orientation.is_equal_approx(Basis.IDENTITY), "The stitched panels turn")
	_check(field.ball_motion.position.is_equal_approx(gate) and field.ball_motion.kick_count == 0,
			"The ball by the gate stays put")
	for i in ceili(3.7 / dt):
		await _tick()
	if scene._woodland and not scene._woodland.building:
		var visible: Node3D = scene._woodland.park.pitch.practice
		var gap: Vector3 = visible.global_position - play.spare.position
		_check(visible.is_visible_in_tree() and Vector2(gap.x,gap.z).length() < .01, "Visible football follows the strike")

	# Approach the resting ball from the field side. Stop short of toe
	# contact and press the same button as a player taking a set shot.
	var stopped: Vector3 = play.spare.position
	var behind := Vector3.FORWARD if stopped.z > 1.7 else Vector3.BACK
	scene.set_player_position(stopped + behind*.459 + Vector3.UP*.08)
	_face(PI if behind == Vector3.FORWARD else 0.)
	for i in 30:
		await _tick()
	var before: int = play.spare.kick_count
	_check(scene.interaction_at(scene.player_position()) == &"kick" and scene._request.visible, "A kick is offered within reach")
	await _observe("ready")
	scene._request.pressed.emit()
	_check(play.spare.kick_count == before + 1 and not scene.request_interaction(&"kick"), "One tap takes one shot")
	for i in ceili(.36 / dt):
		await _tick()
	_check(play.spare.position.distance_to(stopped) > .36, "The visible ball leaves the shoe")
	await _observe("shot")
	_check(field.kick_target(Vector3(42.,1.8,.5)) == null, "No kick from above the ball")
	scene.set_player_position(Vector3(61.,.08,5.))
	_face(-PI*.5)
	for i in 20:
		await _tick()
	await _walk_to(Vector2(65.,5.),"path")
	_check(field.invited and field.invitation_count == 1, "Rejoining the path still brings the butterfly")
