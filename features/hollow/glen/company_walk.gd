extends RefCounted
## A route-space dance between the ordinary water deliveries. We never
## touch the service state, cancel a job or create another version of Pip.
const G := preload("res://features/hollow/glen/garden.gd")
const R := preload("res://features/hollow/council/craft/resident.gd")
const PATH := G.WALK
const DAISY := Vector3(36.0,2.2,-39.8)
const WEST := Vector3(25.02,2.68,-33.50)
const DOOR := Vector3(26.10,2.69,-38.42)
var glen: Node3D
var friends: Node3D
var caller: Node3D
var route: Node
var _p := Vector3.INF
var _s := Vector3.INF
var _elapsed := 0.0
var _here := false
var _together := false
var _flight := false
var _table := 0.0
var _post_shown := false
var _post_old := Transform3D()
var _old_dipper := []
var _old_ewer := []
var _call := false
var near_flower := false
var leading_pip := false
var pip_ready := false
var lesson := 0.0
var _splash := 0.0

func setup(view: Node3D, meal: Node3D) -> void:
	glen = view
	route = glen.route
	friends = glen.day.rounds.neighbours
	caller = meal
	friends.idle_visit = _idle

func _next(feet: Vector3, data: Dictionary) -> Vector3:
	# Give a player who turns around the whole path back to the house.
	# Walking a little way ahead is enough, there is no leashing.
	var stops: Array = data.outing.stops
	if feet.x < 30.4:
		return Vector3(minf(30.1,feet.x+1.36),3.12,lerpf(feet.z,-35.35,.5))
	if feet.x < 34.8:
		return Vector3(feet.x+1.41,2.90,-35.21)
	if feet.distance_to(DAISY) < 2.6 or glen.mode == "tickle" and glen._target == 6:
		return DAISY + Vector3(.44, .48+.025*sin(_elapsed*4.4),-.48)
	if "daisy" not in stops and feet.x < 37.4 and feet.z <= -34.7:
		return Vector3(35.75,2.86,clampf(feet.z-1.12,-39.83,-36.0))
	if feet.x > 48.0:
		return feet + Vector3(-.82,.97,-.63)
	if glen.mode != "":
		return feet + Vector3(-1.31,1.02,-1.89)
	var orbit := .33*sin(_elapsed*.8)
	return Vector3(clampf(feet.x+.96+orbit,35.3,47.55),3.13,clampf(feet.z-.82,-42.44,-29.85))

func _fly(start: Vector3, finish: Vector3, delta: float, speed: float) -> Vector3:
	if not start.is_finite():
		return finish
	var length := start.distance_to(finish)
	if length < .005:
		return finish
	var pass_above := start.move_toward(finish,speed*delta)
	var high := smoothstep(.28,1.25,length)
	pass_above.y = lerpf(pass_above.y,3.46,high*minf(1.0,delta*4.5))
	return pass_above

func _idle(n: Node3D, delta: float) -> void:
	if not is_instance_valid(glen) or not glen._active or glen.day.beat != &"morning" or glen.day.away:
		return
	_here = true
	var d: Dictionary = glen.record.state
	var feet: Vector3 = route.traversal.local_feet
	var seated: bool = caller.seating()
	var ready: bool = PATH.gathering(d) or seated or caller.pending()
	var call := PATH.calling(d) and feet.z < -36.85 and feet.x > 24.9 and feet.x < 29.75
	var together := PATH.together(d) and feet.x >= 23.5 and feet.z > -39.6
	if feet.x >= 32.0 and PATH.together(d):
		together = true
	var tending: bool = glen.day.garden.hands.active or glen.day.rounds.watching or glen.day.garden.watching
	call = call and not tending and glen.mode == ""
	if tending and not seated:
		together = false
	var face: Vector3 = feet + Vector3.UP*.77
	var goal: Vector3 = n.pip.position
	var berry: Vector3 = n.sorrel.position
	var second_look: Vector3 = n._sorrel_aim
	var wave := .0
	_flight = false
	_call = call
	_together = together
	if ready:
		goal = WEST if feet.z < -35.5 and not seated else caller.spot(1)
		berry = caller.spot(2)
		second_look = caller.spot(1)+Vector3.UP*.56
		if seated:
			face = caller.focus(1)
			second_look = caller.focus(2)
			wave = .5 + .41*sin(_elapsed*3.8)
	elif call:
		goal = DOOR + Vector3.UP*(.065*sin(_elapsed*3.6))
		if feet.z < -39.9:
			goal += Vector3(.14,.055,-.9)
		wave = .64 + .31*sin(_elapsed*5.0)
	elif together:
		goal = _next(feet,d)
		if goal.distance_to(DAISY) < 1.34:
			if lesson > 0.0 and lesson < 3.3:
				var reach := _lean(lesson,.08,1.06)+_lean(lesson,1.43,2.43)
				var top: Vector3 = DAISY + glen.beds[6].bloom_point()
				goal = goal.lerp(top+Vector3(.22,-.44,-.17),reach)
				face = top
				wave = reach
			elif glen.mode == "tickle":
				var water: bool = glen._success
				goal.y += .13 if water else -.08
				face = feet + Vector3.UP*.78 if water else DAISY + glen.beds[6].bloom_point()
				wave = .8 if water else .23
		elif _splash > 0:
			goal.y += .25*sin(_splash*PI)
			wave = .89
		else:
			goal.y += .053*sin(_elapsed*3.1)
	if not _p.is_finite():
		_p = n.pip.position
		_s = n.sorrel.position
	if call or together or ready or _p.distance_to(goal) > .10:
		var old := _p
		_p = _fly(_p,goal,delta,4.25)
		var excess := _p.distance_to(goal)
		_flight = excess > .48
		n.pip.position = _p
		n._pip_speed = minf(1.0,_p.distance_to(old)/maxf(.001,delta*4.1))
		n._pip_heading = goal if _flight else face
		n._pip_aim = goal.lerp(face,.18) if _flight else face
		n._nod = .23+.17*sin(_elapsed*3.8) if not _flight else 0.0
		n._smile = .86
		n._raise = .43 + .58*wave
	else:
		_p = n.pip.position
	leading_pip = call or ready or together or _flight
	if ready or _s.distance_to(berry) > .10:
		var last := _s
		_s = _fly(_s,berry,delta,3.26)
		n.sorrel.position = _s
		n._sorrel_speed = minf(1.0,_s.distance_to(last)/maxf(.001,delta*3.2))
		n._sorrel_heading = second_look
		n._sorrel_aim = second_look
		n._arm = .32 + .22*sin(_elapsed*2.1)
	else:
		_s = n.sorrel.position
	_table = move_toward(_table,1.0 if ready and _p.distance_to(caller.spot(1)) < .25 else 0.0,delta*2.2)
	pip_ready = ready and _table > .73
	near_flower = together and goal.distance_to(DAISY) < 1.34 and not _flight

func _lean(v: float, a: float, b: float) -> float:
	return smoothstep(a,b-.23,v)*(1.0-smoothstep(b-.07,b+.23,v))

func _put_down(held: Array, items: Array, leave: bool) -> void:
	if leave and held.is_empty():
		for child: Node3D in items:
			held.append([child,child.visible])
			child.hide()
	elif not leave and not held.is_empty():
		for pair in held:
			if is_instance_valid(pair[0]):
				pair[0].visible = pair[1]
		held.clear()

func _mail(allowed: bool) -> void:
	var visits: RefCounted = glen.day.rounds.visits
	var row: Dictionary = glen.day.rounds._shown_post
	var snail: Node3D = visits.post.snail
	var present: bool = visits.post.visible and not row.is_empty() and row.get("phase","") == "away"
	if allowed and present:
		if not _post_shown:
			_post_old = snail.transform
		_post_shown = true
		snail.visible = true
		snail.transform = visits.post.global_transform.affine_inverse()*caller.table.global_transform*caller.table.seat(3)
	elif _post_shown:
		_post_shown = false
		if present:
			snail.hide()
			snail.transform = _post_old

func frame(delta: float) -> void:
	_elapsed += delta
	_splash = maxf(0,_splash-delta)
	if not _here:
		_p = Vector3.INF
		_s = Vector3.INF
		_call = false
		_flight = false
		_together = false
		_table = 0
		pip_ready = false
		near_flower = false
		leading_pip = false
	_put_down(_old_dipper,[friends.dipper,friends._kit.shell],leading_pip)
	var meal: bool = caller.seating() or caller.pending() or PATH.gathering(glen.record.state)
	_put_down(_old_ewer,[friends.ewer],_here and meal)
	_mail(meal)
	if _table > 0:
		route.meeting._pip_sit(_table)
		for joint: int in [R.Joint.LEG_L,R.Joint.LEG_R]:
			friends.sorrel._turn(joint,Vector3.RIGHT,-1.17*_table)
	_here = false

func clear() -> void:
	_mail(false)
	_put_down(_old_dipper,[],false)
	_put_down(_old_ewer,[],false)
	_p = Vector3.INF
	_s = Vector3.INF
	_here = false
	_table = 0
	leading_pip = false
	near_flower = false
	pip_ready = false
	lesson = 0

func release() -> void:
	if is_instance_valid(friends):
		friends.idle_visit = Callable()
		clear()
