extends Node3D
## All points are in the trail's frame. The root sits at the six feet,
## so the live palm can breathe beneath them without a second camera spring.
const GUIDE := preload("res://levels/act_i/sunlit_hollow/guide.gd")
const LOOM := preload("res://features/hollow/moss/loom.gd")
const SIZE := 0.62
const HEIGHT := 0.042

var landed_on_hand := false
var landed_on_flower := false
var focus := Vector3.ZERO

enum { AWAY, HOVER, FLOWER, HAND, LEAVE }
var _body: Node3D
var _head: Node3D
var _feet: MeshInstance3D
var _curl: MeshInstance3D
var _wings: Array[MeshInstance3D] = []
var _feelers: Array[Node3D] = []
var _state := AWAY
var _elapsed := 0.0
var _duration := 1.0
var _clock := 0.0
var _beat := 0.0
var _air := 1.0
var _start := Vector3.ZERO
var _away := Vector3.RIGHT
var _yaw := 0.0
var _watch := 0.0
var _last_foot := Vector3.INF
var _last_perch := Vector3.INF

func setup(opening: Node) -> void:
	reset()
	_body = Node3D.new()
	_body.name = "OrchardGuide"
	add_child(_body)
	var source: Node3D
	if is_instance_valid(opening):
		source = opening.get_node_or_null("Survey/InvitationButterfly/OrchardGuide") as Node3D
	if source:
		_copy_parts(source)
	elif is_inside_tree():
		_from_morning()
	else:
		_body.ready.connect(_from_morning, CONNECT_ONE_SHOT)

func _from_morning() -> void:
	# A direct Continue can skip the field. The original constructor needs
	# only a mounted anchor for its starting position, no park or player.
	var guide := GUIDE.new()
	guide.setup(_body)
	_copy_parts(guide.body)
	guide.body.free()

func _joint(host: Node3D, at: Vector3) -> Node3D:
	var pin := Node3D.new()
	host.add_child(pin)
	pin.position = at
	return pin

func _copy_parts(source: Node3D) -> void:
	# Ignore the field's light, visibility, scripts and in-flight joint angles.
	# Only the mesh and material resources are shared. Original nose faces -Z.
	_head = _joint(_body, Vector3(0, 0.008, -0.075))
	for side: float in [-1.0, 1.0]:
		_feelers.append(_joint(_head, Vector3(0.012*side, 0.008, -0.007)))
	for child in source.get_children():
		var part := child as MeshInstance3D
		if not part or not part.mesh:
			continue
		var copy := MeshInstance3D.new()
		copy.mesh = part.mesh
		copy.material_override = part.material_override
		copy.transform = part.transform
		if part.mesh is ArrayMesh:
			_body.add_child(copy)
			copy.rotation = Vector3.ZERO
			_wings.append(copy)
		elif part.position.z < -0.08:
			var feeler := _feelers[0 if part.position.x < 0.0 else 1]
			feeler.add_child(copy)
			copy.position -= _head.position + feeler.position
		elif part.position.z < -0.05:
			_head.add_child(copy)
			copy.position -= _head.position
		else:
			_body.add_child(copy)
	_details()

func _details() -> void:
	var m := LOOM.new()
	for side: float in [-1.0, 1.0]:
		var eye := Vector3(0.018*side, 0.003, -0.018)
		m.oval(eye, Vector3(0.008,0.010,0.008), "160f13", "592c23")
		m.oval(eye + Vector3(0.001,0.004,-0.006), Vector3.ONE*0.0024, "f59847", "ffefbd", 0,0,8)
	m.piece(_head, "TwoCatchlights")
	m.cord([Vector3.ZERO, Vector3(0,-0.009,-0.012), Vector3(0,-0.023,-0.018),
		Vector3(0,-0.036,-0.015), Vector3(0,-0.042,-0.007), Vector3(0,-0.038,0.0),
		Vector3(0,-0.033,-0.003)], [0.0028,0.0023,0.002,0.0017], "56251b", 6)
	_curl = m.piece(_head, "NectarCurl")
	_curl.position = Vector3(0,-0.011,-0.024)
	for side: float in [-1.0, 1.0]:
		for i in 3:
			var step := float(i-1)
			var toe := Vector3(side*(0.040-0.012*absf(step)), 0.0036-HEIGHT, 0.046*step-0.010)
			m.cord([Vector3(0.007*side,-0.009,0.026*step-0.009),
				Vector3(side*0.029,-0.013,0.045*step-0.009), toe,
				toe + Vector3(side*0.005,0,0.007*step)], [0.0042,0.0039,0.0036], "48231f", 7)
			# A tiny dark pad against the light petals and fingers. Its
			# underside is at the same contact height as the tips.
			m.oval(toe, Vector3(0.0054,0.0036,0.0064), "41201c", "613123", 0,0,8)
	_feet = m.piece(_body, "Slippers")

func _go(next: int, duration: float) -> void:
	_start = position
	_state = next
	_elapsed = 0.0
	_duration = duration

func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)

func _choose(dt: float, delta: float, centre: Vector3, foot: Vector3, perch: Vector3,
		kindness: float, visit: float) -> void:
	var away := _flat(centre-foot) if foot.is_finite() else Vector3.RIGHT
	if away.is_zero_approx():
		away = Vector3.RIGHT * 0.001
	var speed := 0.0
	if foot.is_finite() and _last_foot.is_finite():
		speed = _flat(foot-_last_foot).length() / delta
	_last_foot = foot
	var pulled := _state == HAND and _last_perch.is_finite() and (
		not perch.is_finite() or perch.distance_to(_last_perch) > 0.14)
	_last_perch = perch
	_watch = maxf(0.0, _watch-dt)
	if _state == AWAY:
		_away = away.normalized()
		position = centre + 1.52*_away + Vector3.UP*1.01
		_yaw = atan2(_away.x, _away.z)
		show()
		_go(HOVER, 1.03)
	if visit <= 0.0:
		if _state != LEAVE:
			_go(LEAVE, 1.17)
		return
	if _state == LEAVE:
		_go(HOVER, 0.78)
	# A rush buys one short, watchful loop. Waiting or offering again is
	# enough. No departure from the patch or new flower is required.
	var rush := (speed > 2.7 and away.length() < 1.66) or (_state == HAND and speed > 1.1)
	if rush or pulled:
		if _watch <= 0.0:
			_away = away.normalized()
			_go(HOVER, 0.54)
		_watch = 0.79
	var calm := visit >= 0.99 and _watch <= 0.0
	if calm and kindness >= 0.99 and perch.is_finite():
		if _state != HAND:
			_go(HAND, 1.31)
		return
	if _state == HAND or (_state == FLOWER and not calm):
		_go(HOVER, 0.69)
	elif _state == FLOWER and _elapsed > _duration + 5.45 + 0.48*sin(_clock*0.52):
		_away = away.normalized()
		_go(HOVER, 0.83)
	elif calm and _state == HOVER and _elapsed >= _duration + 0.19:
		_go(FLOWER, 0.91)

func frame(delta: float, centre: Vector3, foot: Vector3, perch: Vector3, kindness: float, visit: float) -> void:
	if not _feet or delta <= 0.0 or not is_finite(delta):
		return
	if not centre.is_finite() or not is_finite(visit):
		_vanish()
		return
	if _state == AWAY and visit <= 0.0:
		focus = centre
		return
	var dt := minf(delta, 0.15)
	_clock += dt
	_choose(dt, delta, centre, foot, perch, kindness, visit)
	_elapsed += dt
	var t := minf(1.0, _elapsed/_duration)
	if _state == LEAVE and t >= 1.0:
		_vanish()
		focus = centre
		return
	landed_on_flower = _state == FLOWER and t >= 1.0
	landed_on_hand = _state == HAND and t >= 1.0
	var beside := _away.cross(Vector3.UP)
	var end := centre
	if _state == HAND:
		end = perch
	elif _state == LEAVE:
		end += 2.6*_away + Vector3.UP*1.52
	elif _state == HOVER:
		end += _away*(0.42 + 0.11*sin(_clock*3.1) + _watch*0.37)
		end += beside*(0.32*sin(_clock*2.87)) + Vector3.UP*(0.48 + 0.063*sin(_clock*7.3) + _watch*0.35)
	var old := position
	var s := smoothstep(0.0,1.0,t)
	if _state == HAND:
		# Pause just above the open palm, then try the last few centimetres.
		s = 0.83*smoothstep(0.0,0.68,t) + 0.17*smoothstep(0.70,1.0,t)
	var rise := sin(PI*s)
	var bow := 0.23 if _state == HAND else 0.33
	position = _start.lerp(end,s) + rise*(Vector3.UP*(bow + 0.034*sin(10.8*_clock))
		+ beside*(0.16 + 0.057*sin(_clock*4.3)))
	if t >= 1.0:
		position = end
	var course := _flat(position-old)
	if (_state == HAND or _state == FLOWER) and t > 0.52:
		course = _flat(foot-end) if foot.is_finite() else -_away
	if course.length_squared() > 0.000001 and not (landed_on_flower or landed_on_hand):
		_yaw = lerp_angle(_yaw,atan2(-course.x,-course.z),1.0-exp(-6.6*dt))
	var flying := 1.0
	if _state == HAND or _state == FLOWER:
		flying -= smoothstep(0.76,1.0,t)
	_air = move_toward(_air,flying,dt*8.4)
	if landed_on_hand or landed_on_flower:
		_air = 0.0
	var size := smoothstep(0.0,0.47,_clock)
	if _state == LEAVE:
		size *= 1.0-smoothstep(0.55,1.0,t)
	_body.scale = Vector3.ONE*SIZE*maxf(0.002,size)
	_body.position = Vector3.UP*HEIGHT*_body.scale.y
	_pose(dt)
	focus = position + _body.position

func _pose(dt: float) -> void:
	_beat += dt * (16.0 + 1.74*cos(_clock*4.5) + 5.0*_watch)
	var sip := 0.0
	if landed_on_flower:
		var since := _elapsed-_duration
		sip = smoothstep(0.12,0.58,since) * (0.79 + 0.21*cos(6.6*since))
		sip *= 1.0 - smoothstep(1.91,2.38,since)*(1.0-smoothstep(2.6,3.19,since))
	_body.rotation = Vector3(_air*(0.56 + 0.094*sin(_beat)),_yaw,0.14*_air*sin(_beat*0.42))
	_head.rotation.x = -0.095*sip + 0.064*(1.0-sip)*sin(_clock*2.1)
	_feet.scale.y = 1.0 - 0.45*_air
	_curl.scale.y = 0.32 + 0.66*sip
	for feeler in _feelers:
		var side := signf(feeler.position.x)
		feeler.rotation.x = 0.13*sin(_clock*4.8+side) - 0.12*sip
		feeler.rotation.y = 0.09*cos(_clock*3.7+side)
	# Same shoulder hinges and softer hindwing lag as the orchard. At rest
	# a long, slow opening is punctuated by a single quick fold.
	var rest := 0.49 + 0.25*sin(_clock*2.21) + 0.33*pow(maxf(0.0,cos(_clock*1.58)),10.0)
	for wing in _wings:
		var side := signf(wing.position.x)
		var lag := 0.31 if wing.position.z > 0.0 else 0.0
		var stroke := 0.49 + 0.53*sin(_beat-lag)
		var fold := lerpf(rest + 0.026*sin(3.72*_clock+side-lag),stroke,_air)
		# The curved inner margins need a little clearance above the thorax.
		wing.position.x = side*(0.009 + 0.007*clampf((fold-0.64)/0.44,0.0,1.0))
		wing.rotation.z = side*fold

func _vanish() -> void:
	hide()
	_state = AWAY
	landed_on_flower = false
	landed_on_hand = false
	_last_foot = Vector3.INF
	_last_perch = Vector3.INF
	_watch = 0.0
	_air = 1.0
	_elapsed = 0.0
	_beat = 0.0
	_clock = 0.0
	focus = Vector3.ZERO

func reset() -> void:
	_vanish()
	if is_instance_valid(_body):
		_body.free()
	_body = null
	_head = null
	_feet = null
	_curl = null
	_feelers.clear()
	_wings.clear()
