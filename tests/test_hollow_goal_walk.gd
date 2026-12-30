extends "res://tests/test_hollow_pitch_walk.gd"
## Set up one practice ball and let the same stick, feet and rolling
## movement used in the rest of the park put it in the net.
var shot := -1
var net_tick := -1
var flex := 0.0
var before := Vector3.ZERO

func _tick() -> void:
	await super()
	var play = scene.trail.kickabout
	if shot<0 and play.spare.kick_count>0:
		shot=ticks
		print("CONTACT ",ticks," feet=",scene.player_position()," toes=",play.spare._previous," ball=",play.spare.position," velocity=",play.spare.velocity)
		await _observe("kick")
	if shot>=0 and ticks==shot+roundi(.24/dt):
		await _observe("flight")
	if net_tick<0 and play.goals>0:
		net_tick=ticks
		await _observe("line")
	if flex==0. and play.shake[1]>0.:
		await _observe("mesh")
	flex=maxf(flex,play.shake[1])

func _walk() -> void:
	var field=scene.trail
	var play=field.kickabout
	scene.set_player_position(Vector3(62.31,.071,-17))
	_face(-PI*.5)
	play.spare.reset(Vector3(65,0,-17))
	before=field.ball_motion.position
	for i in 47:
		await _tick()
	_check(play.goals==0 and play.spare.kick_count==0,"At rest both balls wait on the grass")
	await _observe("ready")
	if not await _walk_to(Vector2(66.47,-17.), "follow",.93):
		return
	for i in ceili(1.45/dt):
		await _tick()
	print("PRACTICE feet=",scene.player_position()," ball=",play.spare.position," spin=",play.spare.orientation," goals=",play.goals," flex=",flex)
	_check(shot>0 and net_tick>shot and play.last_end==1,"The right-side goal follows a foot contact")
	_check(play.goals==1 and flex>.02 and play.shake[1]<flex*.24,"The net tightens again with one goal counted")
	_check(player._controls_enabled and not field.inviting,"The goal leaves the player in control")
	_check(field.ball_motion.position.is_equal_approx(before) and field.ball_motion.kick_count==0,"The original ball waits by the gate")
	_check(not play.spare.orientation.is_equal_approx(Basis.IDENTITY),"The spare rolls")
	_face(PI*.5)
	var free:=await _walk_to(Vector2(62.,-17.), "back",.83)
	_check(free, "Walking away from a scored goal stays possible")
