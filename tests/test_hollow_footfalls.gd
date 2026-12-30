extends "res://tests/test_hollow_pitch_walk.gd"
## Run the approach, turn, jump, let the wind die and change scale. Only
## woodland steps can catch light. The ordinary park and drive stay earthy.
func _walk() -> void:
	var wind=scene.footfalls
	if not _check(wind!=null and wind._live.is_empty() and wind._legacy.layers==0,"No tubular graphic on the story instance"):
		return
	_check(wind._ground(Vector3(42.,.0,5.))==wind.SOIL and wind._ground(Vector3(42.,.0,1.7))==wind.GRASS,"Pick up petals on dirt and blades on turf")
	var on_path:int = wind.contacts
	await _walk_to(Vector2(32.,5.),"walk")
	_check(wind.contacts==on_path,"Walk without a sprint burst")
	var strongest := 0
	var samples := 0
	var last := Vector3.ZERO
	var separated := true
	var correct := true
	var emitted_light := false
	Input.action_press(&"sprint")
	player.set_touch_move(Vector2(0,1))
	for j in 105:
		var move:=Vector3.RIGHT.rotated(Vector3.UP,-player._camera_yaw)
		player.set_touch_move(Vector2(move.x,move.z))
		await _tick()
		strongest=maxi(strongest,wind._live.size())
		if wind.contacts!=on_path:
			on_path=wind.contacts
			if samples>0 and wind.last_origin.distance_to(last)<.14: separated=false
			last=wind.last_origin
			samples+=1
			var where:Vector3=scene.player_position()
			if absf(last.y-where.y)>.071 or where.distance_to(last)>.61: correct=false
			print("FOOT ",samples," t=",ticks," at ",last," body ",where)
		if j in [23,42,81]:
			await _observe("sprinting")
		emitted_light=emitted_light or wind._counts[wind.LIGHT]>0
	Input.action_release(&"sprint")
	player.set_touch_move(Vector2.ZERO)
	for j in 12: await _tick()
	_check(samples>=4 and strongest>4 and separated and correct,"Distinct grounded footsteps during a real sprint")
	_check(not emitted_light,"No sparkles on the human path")
	for j in 91: await _tick()
	_check(wind._live.is_empty() and wind._counts[0]==0 and wind._counts[1]==0,"Thrown leaves and dust settle after stopping")
	await _observe("settled")
	var at:Vector3=scene.player_position()
	wind._disturb(at,Vector3.RIGHT,0,wind.SMALL)
	wind._drift(.12)
	_check(wind._counts[wind.LIGHT]==2,"A pair of glints catches on a miniature footfall")
	scene.set_player_position(Vector3(42.,.15,-2.))
	_face(0.)
	for j in 8: await _tick()
	_check(wind._live.is_empty(),"A large position change clears old material")
	Input.action_press(&"sprint")
	player.set_touch_move(Vector2(0.,-1.))
	for j in 31: await _tick()
	await _observe("grass")
	Input.action_press(&"jump")
	var up := false
	var leaving := -1
	var airborne_contact := false
	for j in 39:
		await _tick()
		if j==3: Input.action_release(&"jump")
		if not scene.runner.is_on_floor() and scene.player_position().y>.24:
			if not up: leaving=wind.contacts
			up=true
			if leaving!=wind.contacts: airborne_contact=true
			if j==14: await _observe("jump")
	Input.action_release(&"jump")
	Input.action_release(&"sprint")
	player.set_touch_move(Vector2.ZERO)
	_check(up and not airborne_contact,"No fresh footfalls in the air")
	for j in 24: await _tick()
