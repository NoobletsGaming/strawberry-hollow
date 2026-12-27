extends RefCounted
## One pair of mittens. The original nest performer lends Briar and her
## existing reel only after the giggle. No camera, input or save authority.
const BRIDGE := preload("res://features/hollow/making/woven_bridge.gd")
const PARTNER := preload("res://features/hollow/moss/labour/briar.gd")
const RESIDENT := preload("res://features/hollow/council/craft/resident.gd")
const MOUTH := Vector3(-1.17,2.20,-26.79)
const TOE := Vector3(-1.55,2.20,-24.97)
const PATH := [
	Vector3(16.77,2.20,-30.92), Vector3(14.92,2.20,-30.93),
	Vector3(10.57,2.20,-32.30), Vector3(4.12,2.20,-32.42),
	Vector3(1.19,2.20,-31.32), Vector3(-0.48,2.20,-29.56), BRIDGE.BRIAR
]

var actor: RESIDENT
var ready := false
var testing := false
var away := false
var _day: Node
var _bridge: BRIDGE
var _carry: Node
var _partner: PARTNER
var _path := Curve3D.new()
var _length := 0.0
var _distance := 0.0
var _stride := 0.0
var _travel := 0.0
var _speed := 0.0
var _clock := 0.0
var _linger := 0.0
var _side := 0.0
var _detour := Vector3.ZERO
var _live := false
var _tread := -1.0
var _second := false
var _back := false
var _entered := false


func setup(day: Node, bridge: BRIDGE, restored := false) -> void:
	if _day == day and _bridge == bridge:
		return
	reset()
	_day = day
	_bridge = bridge
	_carry = day.route.moss.carry
	if not is_instance_valid(_carry):
		return
	_partner = _carry._partner
	actor = _partner.actor
	# Supply restored only before the first draw, when the runner is still
	# at the pillow. Never seek the actor on a warm wake or a menu reopen.
	if restored and available() and day.route.traversal.local_feet.x > 23.8:
		var plan: Dictionary = day.garden.sim.making.state()
		if _entrusted(plan):
			_borrow()
			_distance = _length
			actor.position = BRIDGE.BRIAR
			actor.rotation.y = -0.76
			actor.reset_physics_interpolation()
			ready = true


func _settled() -> bool:
	if not is_instance_valid(_day) or not is_instance_valid(_bridge) or not is_instance_valid(actor) \
			or not is_instance_valid(_carry) or not _carry._active or _carry._partner != _partner:
		return false
	var route: Node = _day.route
	return route.council.joined and route.council.beat == &"follow" and route.council.company.builder_away \
		and route.council.company.builder == actor and route.moss.builder == actor and _partner.actor == actor \
		and route.moss.completed and route.moss.beat == &"rest" and _carry._beat == &"rest"


func available() -> bool:
	return _settled() and _day.beat == &"morning" and is_instance_valid(_day.garden) \
		and is_instance_valid(_day.rounds) and is_instance_valid(_day.rounds.service) \
		and _day.rounds.service._bound() and _carry.bank_visit == away \
		and (away or actor.position.distance_to(PARTNER.NEST_SIDE) < 0.82)


func _borrow() -> void:
	away = true
	_carry.bank_visit = true
	_distance = 0.0
	_speed = 0.0
	_detour = Vector3.ZERO
	_side = 0.0
	_path.clear_points()
	var start := actor.position
	start.y = 2.20
	_path.add_point(start)
	for i in PATH.size():
		var at: Vector3 = PATH[i]
		var prior: Vector3 = PATH[i-1] if i > 0 else start
		var tangent := Vector3.ZERO
		if i+1 < PATH.size():
			tangent = prior.direction_to(PATH[i+1]) * minf(0.43,prior.distance_to(at)*0.24)
		_path.add_point(at,-tangent,tangent)
	_length = _path.get_baked_length()


func _release() -> void:
	if away and is_instance_valid(_carry) and _carry._partner == _partner:
		_carry.bank_visit = false
		if is_instance_valid(_partner.line):
			_partner.line.hide()
	away = false
	ready = false
	testing = false
	_live = false
	_linger = 0.0
	_travel = 0.0


func _entrusted(plan: Dictionary) -> bool:
	return not plan.is_empty() and plan.supplied and plan.delegated and not plan.complete


func _walk(dt: float, goal: Vector3, pace: float) -> Vector3:
	var foot := actor.position
	foot.y = goal.y
	var next := foot.move_toward(goal,dt * pace)
	var moved := next - foot
	_travel = lerpf(_travel,minf(1.0,moved.length()/(dt*1.12)),1.0-exp(-10.0*dt))
	_stride += moved.length()*8.7
	actor.position = next + Vector3.UP * (0.018*absf(sin(_stride))*_travel)
	return moved


func _path_step(dt: float, to_bank: bool, feet: Vector3) -> Vector3:
	var end := _length if to_bank else 0.0
	var speed := 2.06 if to_bank else 1.61
	_speed = move_toward(_speed,speed*smoothstep(0.0,0.42,absf(_distance-end)),dt*4.2)
	_distance = move_toward(_distance,end,maxf(0.38,_speed)*dt)
	var mark := _path.sample_baked(_distance)
	# Follow the same bend in both directions. Keep to one side until
	# Chibi has passed. The front of the bed is clear, the back has a stump.
	var ahead := _path.sample_baked(minf(_length,_distance+0.19)) - _path.sample_baked(maxf(0.0,_distance-0.19))
	var across := Vector3(-ahead.z,0,ahead.x).normalized()
	var gap := mark - feet
	var weight := 1.0 - smoothstep(0.42,1.26,gap.length())
	if weight < 0.001:
		_side = 0.0
	elif _side == 0.0:
		_side = 1.0 if across.dot(gap) >= 0.0 else -1.0
	var avoid := across * _side
	if mark.x > 14.7:
		avoid = Vector3.BACK if mark.z >= -31.25 else Vector3.RIGHT
	elif mark.z > -29.4:
		avoid = Vector3.RIGHT
	_detour = _detour.move_toward(avoid*(weight*0.60),dt*1.94)
	return _walk(dt,mark+_detour,2.22 if to_bank else 1.92)


func _test_step(dt: float, feet: Vector3) -> Vector3:
	# Let the player pass. Both soft strikes require a boot actually on
	# the fully paid surface. Never rock the collision body itself.
	# Out by the first seam the landing and her answer are in sight beyond
	# Chibi's shoulder. Use the mouth of the bridge in both directions.
	var passing := absf(feet.x-BRIDGE.LIP.x) < 0.74 and feet.z > BRIDGE.LIP.z-0.38 \
		and feet.z < TOE.z+0.68
	if not _bridge.walkable or passing or actor.position.distance_to(feet) < 0.51:
		_back = true
	if _back:
		# Take the other edge as Chibi sets off. She can walk straight past.
		var mouth := MOUTH
		if passing and feet.x < BRIDGE.LIP.x+0.14:
			mouth.x += 0.274
		var back := _walk(dt,mouth if _entered else BRIDGE.BRIAR,1.56)
		if _entered and actor.position.distance_to(mouth) < 0.036:
			_entered = false
		elif not _entered and actor.position.distance_to(BRIDGE.BRIAR) < 0.03:
			testing = false
			_linger = 1.62
		return back
	if not _entered:
		var entry := _walk(dt,MOUTH,1.54)
		if actor.position.distance_to(MOUTH) < 0.036:
			_entered = true
		return entry
	var pace := lerpf(0.77,1.53,smoothstep(0.0,0.54,actor.position.distance_to(TOE)))
	var step := _walk(dt,TOE,pace)
	if actor.position.distance_to(TOE) < 0.046:
		if _tread < 0.0:
			_bridge.step(actor.position,0.46)
			_tread = 0.0
		_tread += dt
		if _tread >= 0.84 and not _second:
			_bridge.step(actor.position,0.82)
			_second = true
		if _tread > 1.93:
			_back = true
	return step


func _perform(dt: float, movement: Vector3, feet: Vector3, piece: int, p: float) -> void:
	var working := piece >= 0 and piece < 6 and ready
	var reach := 0.0
	var gaze := BRIDGE.LIP + Vector3.BACK*1.16
	var smile := 0.15
	var answer := 0.0
	var worry := -0.11
	var lean := -0.047
	var eyes := feet + Vector3.UP*0.81
	var close := feet.distance_to(actor.position) < 3.25
	var clip := &"Walk" if _travel > 0.16 else &"Idle"
	if working:
		# Hold the moving selvedge, not the finished centre of the bay.
		gaze = BRIDGE.anchor(piece)
		if piece < 4 and _bridge._bays.size() == 4 and _bridge._bays[piece].visible:
			var bay := _bridge._bays[piece]
			gaze = _bridge.to_local(bay.to_global(Vector3(0.40,0.045,BRIDGE.BAY*0.49)))
		reach = smoothstep(0.01,0.18,p)*(1.0-smoothstep(0.86,1.0,p))
		clip = &"Pull" if piece < 4 else &"Brace"
		lean = 0.11 + 0.07*sin(p*TAU*1.8)
		smile = 0.24 + 0.36*smoothstep(0.72,1.0,p)
		worry = -0.29
	elif testing:
		var pleased := smoothstep(0.89,1.35,_tread)
		var watching := feet.distance_to(TOE) < 5.5
		gaze = (TOE+Vector3.BACK*0.15).lerp(eyes if watching else BRIDGE.END,pleased)
		# Pausing for a second test, then one small lift of her hand as
		# she turns back to Chibi. Nothing to claim or dismiss.
		if watching and _second and not _back:
			answer = smoothstep(1.05,1.37,_tread)*(1.0-smoothstep(1.63,1.91,_tread))
		lean = 0.22 - pleased*0.41
		worry = 0.61 - 0.48*pleased
		smile = 0.04 + 0.84*pleased
	elif close:
		gaze = eyes
		smile = 0.46
		lean = 0.13*sin(2.1*_clock)
	var facing := gaze - actor.position
	facing.y = 0.0
	if movement.length_squared() > 0.000001:
		facing = movement
	if facing.length_squared() > 0.000001:
		actor.rotation.y = lerp_angle(actor.rotation.y,atan2(facing.x,facing.z),1.0-exp(-8.4*dt))
	var pull := reach * (0.76 + 0.24*sin(TAU*p*2.0))
	actor.perform(dt,clip,gaze,lean,smile,worry,0.17+0.56*pull+0.83*answer,0.0)
	if reach > 0.01:
		var end := _bridge.to_global(gaze)
		_partner._reach(RESIDENT.Joint.ARM_R,actor._hand,end,0.79*pull)
		actor._tie()
		var start := actor._right.to_global(actor._hand)
		_partner.line.draw_end(start,end,Vector3(0.02,-0.075+0.045*pull,0),reach)
	else:
		_partner.line.hide()


func advance(delta: float, plan: Dictionary, invited := false, piece := -1, progress := 0.0) -> void:
	if not _settled():
		_release()
		return
	if delta <= 0.0 or _day.opening._is_paused():
		return
	var dt := minf(delta,0.125)
	_clock += dt
	var feet: Vector3 = _day.route.traversal.local_feet
	var open: bool = available() and not plan.is_empty() and plan.supplied
	var duty: bool = open and not plan.complete and (invited or _entrusted(plan))
	if not away:
		if not duty:
			return
		_borrow()
	if duty:
		_linger = 2.36 if ready else 0.0
	elif _live and open and plan.complete and _bridge.walkable and ready \
			and _day.garden.sim._world.tick - plan.finished_at <= 2:
		testing = true
		_tread = -1.0
		_second = false
		_back = false
		_entered = false
	_linger = maxf(0.0,_linger - dt)
	var wait: bool = duty or (open and _linger > 0.0)
	var moved := _test_step(dt,feet) if testing else _path_step(dt,wait,feet)
	ready = wait and not testing and _distance >= _length-0.025 \
		and actor.position.distance_to(BRIDGE.BRIAR) < 0.64 and _travel < 0.24
	_live = duty and ready and (_entrusted(plan) or piece == plan.next_piece)
	if _live and _entrusted(plan):
		piece = plan.next_piece
		progress = plan.progress
	_perform(dt,moved,feet,piece if _live else -1,clampf(progress,0.0,1.0))
	if not testing and not wait and _distance <= 0.001 and actor.position.distance_to(_path.get_point_position(0)) < 0.65:
		_release()


func reset() -> void:
	_release()
	_day = null
	_bridge = null
	_carry = null
	_partner = null
	actor = null
