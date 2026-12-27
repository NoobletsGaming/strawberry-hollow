extends Node3D
## Route coordinates, local +Z forward. The caller owns travel, the clock,
## garden.guest.visit(perch) / end_visit() and the lasting gift decision.
## Advance once AFTER garden.advance, even off route (foot = Vector3.INF).
const PLAN := preload("res://features/hollow/neighbours/friendship.gd")
const MAKER := preload("res://features/hollow/neighbours/maker.gd")
const LOOM := preload("res://features/hollow/moss/loom.gd")
const EYES := preload("res://features/hollow/moss/mouse/eyes.gdshader")
const BEE := preload("res://features/hollow/meadow/bee.gd")
const BODY := preload("res://features/hollow/meadow/bee_body.gd")
# Leave the entrance to the bee's reed door open from the west.
const TEA := Vector3(28.34,2.2,-38.34)
const STOP := TEA + Vector3(-0.34,0,0.09)
const YAW := 1.03
const LIPS: Array[Vector3] = [Vector3(-0.014,0.195,0.287),Vector3(0.085,0.319,0.057)]
const BACK := Vector3(0,0.206,-0.103)
var perch := TEA + Vector3(0.13,0.285,-0.06)
var snail: Node3D
var pouch: Node3D
var _friend: BEE
var _tray: Node3D
var _neck: Node3D
var _cheeks: Node3D
var _eyes: Node3D
var _feelers: Array[Node3D] = []
var _cups: Array[Node3D] = []
var _drop: Node3D
var _letter: Node3D
var _clock := 0.0
var _together := 0.0
var _gaze := 0.0
var _worn := 0.0
var _present := false


func _hinge(host: Node3D, at: Vector3, title: String) -> Node3D:
	var joint := Node3D.new()
	joint.name = title
	host.add_child(joint)
	joint.position = at
	return joint


func setup(garden: Node) -> void:
	reset()
	_friend = garden.guest as BEE
	_tray = _hinge(self,TEA,"APlaceForTwo")
	_cups = MAKER.tea(_tray,LIPS)
	var m := LOOM.new()
	m.oval(Vector3.ZERO,Vector3(0.011,0.015,0.011),"c6771d","ffcc59")
	m.oval(Vector3(-0.004,0.005,0.009),Vector3.ONE*0.0034,"ffefb9","fffcef")
	_drop = m.piece(_tray,"OneLastDrop")
	_drop.hide()
	pouch = MAKER.bag(self,false)
	pouch.hide()
	snail = _hinge(self,STOP,"Postmaster")
	snail.hide()
	_shell(m)
	_face(m)


func _shell(m: LOOM) -> void:
	# The soft sole spreads under the load and comes to a little point.
	m.cord([Vector3(0,0.005,-0.385),Vector3(0,0.058,-0.304),Vector3(0,0.091,-0.213),
			Vector3(0,0.105,-0.07),Vector3(0,0.106,0.064),Vector3(0,0.166,0.14),
			Vector3(0,0.204,0.168)], [0.003,0.058,0.092,0.104,0.108,0.093,0.056],"ffbf53",17)
	m.piece(snail,"SoftFoot").scale.y = 0.54
	m.oval(BACK, Vector3(0.137,0.178,0.188),"7b3224","eb8841",0,0.025,32)
	for side: float in [-1,1]:
		var coil := []
		var widths := []
		for i in 77:
			var t := i / 76.0
			var angle := 10.64*t + 0.81
			var r := 0.008 + 0.157*t
			var x := 0.133 * sqrt(1.0 - r*r/0.033)
			coil.append(BACK + Vector3(side*x, sin(angle)*r, cos(angle)*r))
			widths.append(0.007 + 0.021*t)
		m.cord(coil,widths,"eda04c",10)
	m.piece(snail,"ChestnutSpiral")
	_letter = MAKER.bag(snail,true)
	_letter.position = Vector3(-0.16,0.146,-0.101)
	_letter.rotation.y = -PI/2


func _face(m: LOOM) -> void:
	_neck = _hinge(snail,Vector3(0,0.105,0.109),"LookUp")
	m.cord([Vector3(0,-0.052,-0.036),Vector3.ZERO,Vector3(0,0.067,0.047),
			Vector3(0,0.124,0.088)],[0.042,0.088,0.083,0.092],"ffbf53",19)
	m.piece(_neck,"Neck")
	var head := _hinge(_neck,Vector3(0,0.149,0.104),"Cheeks")
	_cheeks = head
	m.oval(Vector3.ZERO,Vector3(0.107,0.098,0.109),"ffb34a","ffde82",0,0,27)
	m.oval(Vector3(0,-0.014,0.108),Vector3(0.018,0.016,0.004),"9e4324","6d2a21")
	m.oval(Vector3(0,-0.023,0.11),Vector3(0.011,0.006,0.004),"d0523e","ff9675")
	for s: float in [-1,1]:
		m.oval(Vector3(0.065*s,-0.012,0.084),Vector3(0.019,0.011,0.006),"f67c47","ffab67",0.16*s)
		m.cord([Vector3(0.03*s,0.044,0.094),Vector3(0.041*s,0.049,0.088),
				Vector3(0.051*s,0.046,0.084)],[0.001,0.003,0.001],"c06529")
	m.piece(head,"Smile")
	_eyes = _hinge(head,Vector3.UP*0.018,"Glance")
	var glass := ShaderMaterial.new()
	glass.shader = EYES
	for s: float in [-1,1]:
		m.oval(Vector3(s*0.041,0,0.099), Vector3(0.015,0.016,0.011),"2f1c15","72321d",0,0,16)
		var stalk := _hinge(head,Vector3(0.064*s,0.069,0.018),"Listener")
		_feelers.append(stalk)
	m.piece(_eyes,"Reflections").material_override = glass
	for stem in _feelers:
		m.cord([Vector3.ZERO,Vector3(0,0.066,0.011),Vector3(0,0.116,0.008)],
				[0.012,0.009,0.013],"f0ac48",9)
		m.oval(Vector3(0,0.115,0.008),Vector3.ONE*0.031,"f69a36","ffce76",0,0,14)
		m.piece(stem,"Button")
	var cap := _hinge(head,Vector3(0,0.091,-0.008),"ThePost")
	cap.rotation.z = -0.12
	m.oval(Vector3.ZERO, Vector3(0.068,0.026,0.076),"183d27","39743a",0,0,19)
	m.oval(Vector3(0,0.023,0),Vector3(0.084,0.029,0.078),"154629","497c36",0,0,24)
	m.oval(Vector3(0,-0.005,0.059),Vector3(0.071,0.007,0.054),"184027","367038")
	m.loop(Vector3(0,0.007,0),Vector3.RIGHT*0.074,Vector3.BACK*0.077,0.005,"f4b844")
	m.oval(Vector3(0,0.027,0.079),Vector3(0.009,0.013,0.006),"dc8524","ffce54")
	m.oval(Vector3(0,0.034,0.081),Vector3(0.013,0.005,0.006),"d07722","ffe36e")
	m.cord([Vector3(0,0.036,0.081),Vector3(-0.005,0.044,0.08)],[0.002],"eed078")
	m.piece(cap,"AcornBadge")


func _bow(t: float, at: float, length: float) -> float:
	var u := (t - at) / length
	return smoothstep(0,0.39,u) * (1.0 - smoothstep(0.59,1,u))


func advance(delta: float, foot: Vector3, yaw: float, shared: bool, gifted: bool, familiar := false, at_minute := -1.0) -> void:
	if not is_instance_valid(_friend) or not is_instance_valid(_friend.guest):
		return
	var visitor := _friend.guest as BODY
	snail.visible = foot.is_finite()
	_clock += delta
	var seated := shared and snail.visible and visitor.is_visible_in_tree() and _friend.mode == &"visit" \
			and foot.distance_to(STOP) < 0.19 and _friend._target.distance_to(perch) < 0.08
	_together = _together + delta if seated else 0.0
	_gaze = move_toward(_gaze, 1.0 if seated else 0.0, delta * 2.6)
	var t := _together
	# He remembers the envelope. She follows his look a beat later.
	# The next two tastes are shorter and this time she goes first.
	var turn := _bow(t,8.22,3.62)
	var follow := _bow(t,8.86,3.02)
	var small := _bow(t,13.38,1.05)
	var last := _bow(t,15.42,0.99)
	# On the next visit she knows where to land. She offers the greeting
	# and tastes first. The changing surface follows whichever cup she chose.
	var his_start := 4.43 if familiar else 2.48
	var her_start := 2.48 if familiar else 4.43
	var his := maxf(_bow(t,his_start,1.45),last)
	var hers := maxf(_bow(t,her_start,1.45),small)
	var call := _bow(_together,0.08,0.98) + _bow(_together,0.64,0.91)
	var reply := _bow(_together,1.36,0.76)
	if familiar:
		reply = _bow(t,0.23,0.78) + _bow(t,0.80,0.66)
		call = _bow(t,1.33,0.91)
	if snail.visible:
		snail.position = foot
		snail.rotation.y = yaw
		_neck.rotation = Vector3(-0.056 - 0.14*_gaze - 0.08*call + 0.016*sin(_clock*3.3),
				0.17*_gaze,0.035*sin(_clock*2.05) - 0.088*reply)
		# The eyes lead the turn. Shell, sole and both ties keep their marks.
		_neck.rotation.x = lerpf(lerpf(_neck.rotation.x,0.014,turn),0.200 + 0.027*last,his)
		_neck.rotation.y = lerpf(_neck.rotation.y,-1.21,turn) * (1.0 - his)
		_cheeks.rotation.y = -0.98*_bow(t,8.07,3.45)
		_eyes.rotation.y = -0.12*_bow(t,7.89,3.48)
		_letter.rotation.x = 0.056*sin(_clock*2.7) - 0.09*_bow(t,8.72,2.49)
		_eyes.scale.y = maxf(0.085,1.0 - maxf(his,_bow(fposmod(_clock,4.27),1.89,0.21)))
		for i in 2:
			var side := 2.0*i - 1.0
			var lift := _bow(_together,(1.21 if familiar else 0.11) + 0.45*i,1.12)
			_feelers[i].rotation = Vector3(0.27 - 0.61*lift + 0.064*sin(_clock*2.8 + i),
					0.0,-side * (0.31 - 0.15*lift + 0.08*his))
		_feelers[1].rotation.x += 0.40*_bow(t,9.17,1.60)
	if seated:
		# The normal bee owns flight and the clock. Re-evaluate only its
		# seated joints at this same instant. An answering dip, then her turn.
		var look := _bow(t,5.91,1.56)
		var sip := lerpf(0.33 + 0.22*reply + 0.10*_bow(t,11.23,1.06),0.81 + 0.02*small,hers)
		var glance := (-0.42 + 0.74*look - 0.28*follow) * (1.0-hers)
		# The invitation remains active during a short flight to the hook.
		# Read the same clock as the exchange. On a later visit (or after
		# sleeping through it) she arrives wearing her own satchel.
		var since := at_minute - PLAN.HANDOVER
		var pickup := not familiar and (not gifted or _present)
		var reach := 0.0
		var wings := 0.0
		if pickup:
			reach = smoothstep(-3.05,-0.28,since) * (1.0-smoothstep(1.16,4.19,since))
			wings = smoothstep(-3.48,-2.74,since) * (1.0-smoothstep(3.87,4.57,since))
			# He follows her all the way up. She looks before she lifts.
			_neck.rotation.x -= 0.18*reach
			_feelers[1].rotation.x -= 0.31*reach
			glance = lerpf(glance,0.49,smoothstep(-4.2,-3.2,since)*(1.0-smoothstep(0.15,1.23,since)))
		visitor.position = perch + Vector3(0.199,0.155,0.087)*reach \
				+ Vector3(-0.038,0.086,-0.09)*sin(PI*reach)
		visitor.pose(0.0,wings,0.0,lerpf(sip*_gaze,0.14,wings),0.0,glance*_gaze)
		# pose() sets this height from scratch. Knees yield just enough
		# for the second, lower surface without sliding any of her feet.
		visitor._breast.position.y -= 0.006*small
	_cups[0].position.y = LIPS[0].y - 0.007*smoothstep(his_start+0.38,his_start+0.96,t) - 0.003*smoothstep(15.76,16.01,t)
	_cups[1].position.y = LIPS[1].y - 0.007*smoothstep(her_start+0.40,her_start+1.00,t) - 0.003*smoothstep(13.71,13.99,t)
	_drop.visible = seated and t > 0.24 and t < 1.52
	if _drop.visible:
		var fall := clampf((t - 1.09) / 0.38,0.0,1.0)
		_drop.position = LIPS[1] + Vector3(0.023,0.087 * (1.0 - fall*fall),0.01)
		_drop.scale = Vector3.ONE * maxf(0.02,smoothstep(0.24,0.92,t)*(1.0-smoothstep(1.39,1.52,t)))
	_fit_pouch(visitor,delta,gifted,seated)


func _fit_pouch(visitor: BODY, dt: float, gifted: bool, seated: bool) -> void:
	# The folded blade hangs on the fork by the visitor's right shoulder.
	# It clears the wing roots and the dust already on her other shoulder.
	if seated and not gifted:
		_present = true
	if not seated:
		_present = false
	if gifted and _present:
		_worn = move_toward(_worn,1.0,dt*1.45)
	else:
		_worn = 1.0 if gifted else 0.0
	pouch.visible = visitor.is_visible_in_tree() and (gifted or _present)
	if not pouch.visible:
		return
	var show_flap := smoothstep(0.0,0.56,_together)
	var peg := Transform3D(Basis(Vector3.UP,0.28) * Basis(Vector3.RIGHT,1.21*(1.0-show_flap)),
			TEA + Vector3(0.416,0.507,0.020) + Vector3(0,-0.028,-0.038)*(1.0-show_flap))
	var local := Transform3D(Basis(Vector3.UP,1.08),Vector3(0.078,-0.011,-0.027))
	var worn := global_transform.affine_inverse() * visitor._breast.global_transform * local
	pouch.transform = peg.interpolate_with(worn,smoothstep(0.0,1.0,_worn)).scaled_local(Vector3.ONE*0.43)


func reset() -> void:
	for item in [snail,pouch,_tray]:
		if is_instance_valid(item):
			item.free()
	_friend = null
	snail = null
	pouch = null
	_tray = null
	_feelers.clear()
	_cups.clear()
	_clock = 0.0
	_together = 0.0
	_gaze = 0.0
	_worn = 0.0
	_present = false
