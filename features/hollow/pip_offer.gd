extends Node3D
## A continuation of the clearing. All marks are in ClearingPerformers space.
## The meeting owns the actors and the clock. No second animation player or timers.

const SEAT := Vector3(2.4, -0.12, 0.0)
const PICKUP := Vector3(2.396, -0.025, -0.347)
const OFFER := Vector3(0.79, 0.014, -0.11)
const WATCH := Vector3(2.67, 0.079, -0.57)
const WEB := Vector3(1.72, 0.585, -0.48)
const FRIEND := Vector3(0.08, 0.589, 0.15)
const HOLD := Vector3(0.15, 0.014, 0.0)
const CUP := Vector3(0.23, 0.025, 0.0)
const REED_LINKS := 7

var _meeting: Node
var _props: Node3D
var _pip: Node3D
var _rig: Skeleton3D
var _dipper: Node3D
var _water: Node3D
var _sprout: Node3D
var _carving: Node3D
var _lining: Node3D
var _gleam: Node3D
var _reed: Node3D
var _links: Array[Node3D] = []
var _pip_start: Transform3D
var _tool_start: Transform3D
var _water_start: Transform3D
var _mouth_start: Vector3
var _bone_start: Array[Transform3D] = []
var _tear_visible := false
var _expression := ""
var _active := false
var _clock := 0.0
var _pour := 1.0
var _landing := WEB
var _last_count := 0
var _cheer := 2.0
var _enough := false
var _nod := 0.0
var _shake := 0.0
var _grip := 0.0
var _wrist := Vector3.ZERO
var _contact_offset := Vector3.ZERO
var _attention := FRIEND
var _look := 0.0
var _lean := 0.0


func setup(meeting: Node) -> void:
	_meeting = meeting
	_props = meeting._props
	_pip = meeting._pip
	_rig = meeting._pip_rig
	_dipper = meeting._dipper
	# The original dipper has a shaft, the bowl, then the water at the lip.
	_water = _dipper.get_child(2) as Node3D
	_carving = Node3D.new()
	add_child(_carving)
	_carve_cup()
	_lining = Node3D.new()
	add_child(_lining)
	_meeting._ball(_lining, Vector3(0, 16.2, 0), Vector3(25.6, 17.8, 25.6), Color("d69235"))
	_reed = Node3D.new()
	add_child(_reed)
	for i in REED_LINKS:
		_meeting._rod(_reed, Vector3.DOWN * 0.5, Vector3.UP * 0.5,
			0.010 - i * 0.0006, Color("ab8047").lerp(Color("c99e54"), i / 7.0))
		_links.append(_reed.get_child(-1) as Node3D)
	_sprout = Node3D.new()
	_reed.add_child(_sprout)
	_meeting._ball(_sprout, Vector3.ZERO, Vector3(0.022, 0.020, 0.021), Color("754a2f"))
	for side in [-1.0, 1.0]:
		var leaf := Node3D.new()
		_sprout.add_child(leaf)
		leaf.rotation.z = 0.22 + side * 0.58
		leaf.rotation.x = 0.35 * side
		_meeting._ball(leaf, Vector3(-0.032, 0, 0), Vector3(0.076, 0.023, 0.012),
			Color("84a448") if side > 0 else Color("b3c450"))
		_meeting._rod(leaf, Vector3.ZERO, Vector3(-0.059, 0.0, 0.006), 0.002, Color("dae08b"))
	hide()


## The meeting's little bowl remains at the core. A fluted nut shell, rolled
## edge and a dark hollow read against both the sunlit petals and the silk.
func _carve_cup() -> void:
	var profile := [
		Vector2(0.001, -0.036), Vector2(0.029, -0.034), Vector2(0.055, -0.020),
		Vector2(0.075, 0.003), Vector2(0.081, 0.020), Vector2(0.079, 0.027),
		Vector2(0.070, 0.030), Vector2(0.064, 0.024), Vector2(0.058, 0.006),
		Vector2(0.001, -0.017)
	]
	var colors := ["704029", "90512e", "ad6336", "c77b3c", "764128",
		"f6bd66", "ffe092", "a46133", "7e492a", "68341f"]
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in profile.size():
		var point: Vector2 = profile[i]
		var slope: Vector2 = profile[mini(i+1, profile.size()-1)] - profile[maxi(0, i-1)]
		for j in 32:
			var a := TAU * j / 32.0
			var groove := cos(8.0 * a + 0.26 * i)
			var r := point.x * (1.0 + 0.037 * groove)
			var x := cos(a)
			var z := sin(a)
			var tone := Color(colors[i]).lightened(0.085 * groove)
			surface.set_color(tone)
			surface.set_normal(Vector3(x * slope.y, -slope.x, z * slope.y / 0.79).normalized())
			surface.add_vertex(CUP + Vector3(x*r, point.y + r*0.045*cos(3*a), z*r*0.79))
			if i:
				var a0 := (i-1)*32 + j
				var a1 := (i-1)*32 + (j+1)%32
				for index in [a0, a1, a0+32, a0+32, a1, a1+32]:
					surface.add_index(index)
	var shell := MeshInstance3D.new()
	shell.mesh = surface.commit()
	var grain := StandardMaterial3D.new()
	grain.vertex_color_use_as_albedo = true
	grain.vertex_color_is_srgb = true
	grain.roughness = 0.55
	grain.cull_mode = BaseMaterial3D.CULL_DISABLED
	shell.material_override = grain
	_carving.add_child(shell)
	# A whittled lug gives Pip a place for her thumb on the far side of the cup.
	_meeting._rod(_carving, Vector3(0.271, 0.01, 0), Vector3(0.333, 0.019, 0), 0.018, Color("8d502d"))
	for x in [0.106, 0.123, 0.14]:
		_meeting._ball(_carving, Vector3(x, x*0.09, 0), Vector3(0.012, 0.031, 0.031),
			Color("f3ba5e") if x != 0.123 else Color("77985a"))
	_gleam = Node3D.new()
	_carving.add_child(_gleam)
	_meeting._ball(_gleam, Vector3.ZERO, Vector3(0.122, 0.024, 0.094), Color("7dcdda"))
	_meeting._ball(_gleam, Vector3(-0.017, 0.011, 0.017), Vector3(0.039, 0.005, 0.011), Color("e4fcff"))
	_meeting._ball(_gleam, Vector3(0.025, 0.010, 0.003), Vector3(0.011, 0.006, 0.011), Color("ffffff"))


func _remember() -> void:
	# setup can run long before the meeting. Capture the *last* frame of the smile.
	_active = true
	show()
	global_transform = _props.global_transform
	_pip_start = _pip.transform
	_tool_start = _dipper.transform
	_water_start = _water.transform
	_expression = _meeting._expression
	if is_instance_valid(_meeting._tear):
		_tear_visible = _meeting._tear.visible
	if is_instance_valid(_meeting._pip_mouth):
		_mouth_start = _meeting._pip_mouth.scale
	if _rig:
		for i in _rig.get_bone_count():
			_bone_start.append(_rig.get_bone_pose(i))


func reset() -> void:
	hide()
	if not _active:
		return
	_active = false
	_shake = 0.0
	_pip.transform = _pip_start
	_dipper.transform = _tool_start
	_water.transform = _water_start
	if is_instance_valid(_meeting._pip_mouth):
		_meeting._pip_mouth.scale = _mouth_start
	if is_instance_valid(_meeting._tear):
		_meeting._tear.visible = _tear_visible and _meeting.phase != &"idle"
	for i in _bone_start.size():
		_rig.set_bone_pose(i, _bone_start[i])
	_bone_start.clear()
	if _meeting.phase != &"idle":
		_emote(_expression)
	_clock = 0.0
	_pour = 1.0
	_cheer = 2.0
	_last_count = 0
	_enough = false
	_contact_offset = Vector3.ZERO


func dip(aim: Vector3) -> void:
	_landing = _props.to_local(aim)
	_pour = 0.0


func advance(delta: float, phase: StringName, phase_time: float, aim: Vector3,
		count: int, satisfied: bool) -> void:
	if not _active:
		_remember()
	_clock += delta
	_pour += delta
	_cheer += delta
	if count > _last_count or (satisfied and not _enough):
		_cheer = 0.0
	_last_count = count
	_enough = satisfied
	var target := _props.to_local(aim)
	if not target.is_finite() or target.distance_squared_to(WEB) > 2.0:
		target = WEB
	# Keep the lip over the chosen knot until the bead actually leaves it.
	target = _landing.lerp(target, smoothstep(0.18, 0.35, _pour))
	var t := phase_time
	var tending := t if phase == &"tending" else 3.4
	var goodbye := phase in [&"decline", &"return"]
	var parting := t if goodbye else 0.0
	var fly := 0.0
	var reach := 0.0
	_grip = 0.0
	match phase:
		&"take":
			_grip = smoothstep(0.01, 0.29, t)
			fly = smoothstep(0.46, 1.21, t)
			reach = smoothstep(0.63, 1.25, t)
		&"placing":
			_grip = 1.0
			fly = 1.0
			reach = 1.0
		&"return":
			reach = 1.0 - smoothstep(0.0, 0.76, t)
			fly = 1.0 - smoothstep(0.14, 0.98, t)
			_grip = 1.0 - smoothstep(1.08, 1.38, t)
	var settle := smoothstep(0.26, 0.97, parting) if phase == &"decline" else smoothstep(1.21, 1.77, parting)
	var bow := _beat(parting, 1.19, 1.49, 1.86)
	var answer := _beat(parting, 1.41, 1.68, 1.98)
	var pleased := _beat(_cheer, 0.04, 0.24, 0.70) * fly
	var glance := _beat(_cheer, 0.15, 0.48, 1.16) * fly
	var question := _beat(tending, 1.41, 1.81, 2.39)
	var pour := _beat(_pour, 0.0, 0.18, 0.46)
	var pickup := smoothstep(0.22, 0.77, tending)
	var lift := smoothstep(0.80, 1.21, tending)
	var touch := _beat(tending, 1.13, 1.33, 1.57)
	var crossing := smoothstep(1.89, 3.29, tending)
	var approach := sin(PI * crossing)
	var bank := sin(PI * fly)
	var glide := approach + bank * (1.0 if phase == &"return" else -1.0)
	var present := smoothstep(1.57, 2.37, tending)
	var gather := _beat(tending, 1.56, 1.89, 2.24)
	var air := smoothstep(0.13, 0.81, tending)
	var bob := (0.012 * sin(_clock * 3.7) + 0.005 * sin(_clock * 5.3)) * lift
	var flutter := sin(_clock * 32.0 + 0.7 * sin(_clock * 2.4))
	var prompting := _beat(fposmod(_clock, 8.9), 5.9, 6.7, 7.8) * crossing * (1.0 - fly)
	var pose := SEAT.lerp(PICKUP, pickup)
	pose += Vector3(0.0, 0.194, -0.016) * lift
	pose.y -= 0.035 * touch
	pose = pose.lerp(OFFER, crossing).lerp(WATCH, fly)
	pose += Vector3(0, 0.159, 0.29) * approach
	pose += Vector3(0, 0.23, -0.16) * bank
	pose += Vector3(0.065, -0.042, 0.08) * gather
	pose += Vector3(0.076, 0.045, 0.012) * settle
	pose.y += bob + 0.056 * pleased - 0.041 * bow
	_pip.position = pose
	var yaw := lerpf(2.05, 0.82, smoothstep(0.04, 0.69, tending))
	yaw = lerpf(yaw, 2.24, smoothstep(1.31, 2.12, tending))
	_pip.rotation.y = lerpf(yaw, 2.22, fly) + 0.16 * bank
	var look_at_point := FRIEND.lerp(Vector3(2.19, 0.36 + 0.20 * lift, -0.42),
		_beat(tending, 0.0, 0.49, 1.99) * (1.0 - question))
	look_at_point = look_at_point.lerp(target.lerp(FRIEND, glance), fly)
	var smile := crossing * (0.82 + 0.18 * settle) + 0.18 * bow + 0.24 * pleased
	var holding := smoothstep(0.66, 0.77, tending)
	var arm := Vector3(-0.091, -0.040, -0.117).lerp(Vector3(-0.112, -0.029, -0.105), lift)
	arm = arm.lerp(Vector3(-0.106, -0.014, 0.111), present)
	arm = arm.lerp(Vector3(-0.029, -0.107, 0.116), settle)
	var hand := Vector3(0.745, 0.414, 0.099)
	_lining.visible = _rig != null
	if _rig:
		_rig.reset_bone_poses()
		# The head leads the turn. The petals bank and the feet stream behind
		# her, then swing forward a little as she brakes by Chibi's knees.
		var body := 0.075 * present + 0.31 * glide + 0.085 * touch + 0.12 * bow - 0.11 * pleased
		_meeting._pip_turn("body", Vector3.RIGHT, body)
		_meeting._pip_turn("body", Vector3.BACK, -0.14 * glide + 0.05 * prompting)
		var waist := _rig.find_bone("body")
		_lining.transform = _props.global_transform.affine_inverse() * _rig.global_transform \
			* _rig.get_bone_global_pose(waist) * _rig.get_bone_global_rest(waist).affine_inverse()
		for side in ["_l", "_r"]:
			var sign_side := 1.0 if side == "_l" else -1.0
			var trail := 0.30 + 0.30 * sign_side + 0.23 * sin(_clock * 3.3 + sign_side)
			trail += 0.66 * glide - 0.49 * _beat(tending, 2.81, 3.13, 3.37)
			_meeting._pip_turn("leg" + side, Vector3.RIGHT, -1.3 * (1.0 - air)
				+ air * trail)
			_meeting._pip_turn("leg" + side, Vector3.BACK, sign_side * air * (0.11 + 0.16 * absf(glide)))
			var beat := 0.34 + (0.32 + 0.12 * absf(glide)) * flutter
			_meeting._pip_turn("wing" + side, Vector3.UP, sign_side * lerpf(
				sin(_meeting.time * 3.0) * 0.05, beat + 0.05 * sign_side * glide, air))
			_meeting._pip_turn("wing" + side, Vector3.BACK, sign_side * air * (0.20 + 0.22 * pleased))
		var eye := pose + Vector3.UP * 0.64
		var direction := Basis(Vector3.UP, -_pip.rotation.y) * (look_at_point - eye)
		var turn := atan2(-direction.x, -direction.z)
		var tilt := atan2(-direction.y, Vector2(direction.x, direction.z).length())
		var notice := smoothstep(0.0, 0.28, tending)
		# Open the performance to the lens. A full profile loses the far eye
		# under Pip's curls, especially when she checks on the spider.
		var facing := 2.26 - 0.19 * fly + 0.19 * glance + 0.074 * bow
		var turn_to := lerpf(clampf(turn, -0.58, 0.58), facing - _pip.rotation.y, present)
		_meeting._pip_turn("head", Vector3.UP, turn_to * notice)
		_meeting._pip_turn("head", Vector3.RIGHT, clampf(tilt, -0.28, 0.39) * notice
			+ 0.27 * bow - 0.11 * pleased - 0.14 * question - 0.70 * body)
		_meeting._pip_turn("head", Vector3.BACK, -0.16 * (question + prompting) + 0.12 * glance)
		var celebrate := pleased * (1.0 if satisfied else 0.54)
		var welcome := maxf(maxf(celebrate, bow), maxf(question, 0.5 * prompting))
		_hand("arm_r", Vector3(-0.122 + 0.21 * glide, -0.087, 0.018).lerp(
			Vector3(-0.13, 0.037, 0.107), welcome), air)
		hand = _hand("arm_l", arm.lerp(Vector3(0.049, -0.077 + 0.217 * celebrate, 0.124),
			smoothstep(0.0, 0.17, fly)), smoothstep(0.23, 0.75, tending))
	if is_instance_valid(_meeting._pip_mouth):
		_meeting._pip_mouth.scale.x = lerpf(1.2, 0.79 + 0.42 * smile, pickup)
	var basis := Basis(Vector3.UP, lerpf(1.21 * lift, 0.23, present))
	# Keep the full cup level as Pip inclines her head. The stem pivots
	# around her palm and stays clear of the toe of Chibi's shoe.
	var steady := 0.113 * bow if phase == &"decline" else 0.0
	basis *= Basis(Vector3.BACK, -0.30 * touch + 0.10 * present + 0.14 * settle - steady)
	basis *= Basis(Vector3.RIGHT, 0.43 * present)
	var lug := HOLD.lerp(Vector3(0.313, 0.016, 0.0), present)
	lug.y -= 0.044 * sin(PI * present)
	var tool := _tool_start.interpolate_with(Transform3D(basis, hand - basis * lug), holding)
	# Both palms overlap the shaft for a beat. Release before the first wing stroke.
	var hold := Vector3(0.433, 0.368 + bob, 0.161)
	var transfer := smoothstep(0.39, 0.46, t) if phase == &"take" else _grip
	if phase == &"return":
		transfer = 1.0 - smoothstep(0.98, 1.05, t)
	tool = tool.interpolate_with(Transform3D(basis, hold), transfer)
	_wrist = tool * Vector3(-0.190, -0.014, 0.0)
	var grip_point := Vector3(0.30, 0.36 + (target.y - WEB.y) * 0.11 - pour * 0.012, 0.20)
	_wrist = _wrist.lerp(grip_point, reach)
	_extend(tool, target, reach, pour, present)
	_look = smoothstep(0.04, 0.55, tending)
	_attention = pose + Vector3.UP * 0.63
	var examine := _beat(tending, 2.42, 2.93, 3.39) + 0.23 * prompting
	_attention = _attention.lerp(_dipper.transform * CUP, 0.63 * examine + 0.82 * _grip)
	_lean = 0.08 * crossing * (1.0 - settle) + 0.16 * _grip
	_nod = answer * 0.24 + 0.08 * pleased
	_shake = 0.0
	if phase == &"decline":
		# A glance at the full bowl, a small "no" and back to Pip.
		# Clear her face for their shared bow as the cup comes to rest.
		var consider := _beat(t, 0.0, 0.18, 0.49)
		_attention = _attention.lerp(_dipper.transform * CUP, 0.38 * consider)
		_nod += 0.072 * consider
		_shake = 0.245 * _beat(t, 0.12, 0.36, 0.57) - 0.17 * _beat(t, 0.51, 0.72, 0.96)
		_lean -= 0.063 * _beat(t, 0.15, 0.48, 1.04)
	if tending > 0.65 and tending < 2.95:
		_emote("curious")
	elif (goodbye and parting > 1.42) or pleased > 0.25:
		_emote("happy")
	else:
		_emote("affectionate")


func _beat(t: float, start: float, peak: float, finish: float) -> float:
	return smoothstep(start, peak, t) * (1.0 - smoothstep(peak, finish, t))


func _emote(expression: String) -> void:
	if is_instance_valid(_meeting._face) and _meeting._expression != expression:
		_meeting._expression = expression
		_meeting._face.set_expression(expression)


## Pip has a single bone per arm. The mitten centre comes from the existing mesh,
## in the same authoring units as the smile. Carry from the palm, never the root.
func _hand(bone: String, direction: Vector3, weight: float) -> Vector3:
	var index := _rig.find_bone(bone)
	var mitten := Vector3(18.0 if bone == "arm_l" else -18.0, 29.5, 3.5)
	var local := _rig.get_bone_global_rest(index).affine_inverse() * mitten
	var pose := _rig.get_bone_global_pose(index)
	var desired := _rig.global_basis.inverse() * _props.global_basis * direction
	var swing := ShTwoBoneIK.quaternion_from_to(local, pose.basis.inverse() * desired)
	_rig.set_bone_pose_rotation(index, _rig.get_bone_pose_rotation(index)
		* Quaternion.IDENTITY.slerp(swing, weight))
	return _props.to_local(_rig.to_global(_rig.get_bone_global_pose(index) * local))


## A flexible length of stem unfurls between the little handle and the cup.
## The fixed number of links is shared by every dip, even during long play.
func _extend(tool: Transform3D, target: Vector3, reach: float, pour: float, present: float) -> void:
	var tilt := -0.04 - 0.87 * pour
	var basis := Basis(Vector3.UP, 0.28) * Basis(Vector3.BACK, tilt)
	basis *= Basis(Vector3.RIGHT, 0.42 * (1.0 - pour))
	var lip := target + Vector3(-0.067, 0.118 - 0.064 * pour, 0.052 - 0.024 * pour)
	var end := Transform3D(basis, lip - basis * CUP)
	_dipper.transform = tool.interpolate_with(end, reach)
	_dipper.position.y += 0.11 * sin(reach * PI)
	_carving.transform = _dipper.transform
	var bead := smoothstep(0.06, 0.165, _pour) * (1.0 - smoothstep(0.18, 0.22, _pour))
	var fill := 1.0 - smoothstep(0.157, 0.18, _pour) + smoothstep(0.24, 0.45, _pour)
	_gleam.position = CUP + Vector3(0, 0.026, 0)
	_gleam.scale = Vector3.ONE * maxf(0.015, fill * (1.0 - bead))
	_water.scale = _water_start.basis.get_scale().lerp(Vector3(0.035, 0.041, 0.035), bead) * maxf(0.02, fill)
	_water.position = _water_start.origin + Vector3(0.083, -0.009, 0.0) * bead
	# Extend a short butt into the palm before the longer, supple stem unfurls.
	var grasp := smoothstep(0.70, 1.0, _grip)
	_reed.visible = present > 0.001
	if not _reed.visible:
		return
	var butt := _wrist + _contact_offset * grasp - Vector3(0.064, 0.008, 0)
	var origin := _dipper.position.lerp(butt, present)
	var joint := origin
	for i in REED_LINKS:
		var f := (i + 1.0) / REED_LINKS
		var next := origin.lerp(_dipper.position, f)
		next.y += sin(PI * f) * reach * (0.045 - 0.046 * pour + 0.024 * sin(_clock * 4.3 - f))
		var axis := next - joint
		var link := _links[i]
		link.position = joint.lerp(next, 0.5)
		link.quaternion = ShTwoBoneIK.quaternion_from_to(Vector3.UP, axis)
		link.scale.y = axis.length() + 0.003
		joint = next
	_sprout.position = joint
	_sprout.rotation.z = tilt + 0.08 * sin(6.4 * _clock)
	_sprout.scale = Vector3.ONE * maxf(0.01, smoothstep(0.11, 0.72, reach))


## Runs in the existing meeting modifier, after the ground sit, on a fresh pose.
func pose_chibi(rig: Skeleton3D) -> void:
	if not _active:
		return
	if is_instance_valid(_meeting._tear):
		_meeting._tear.visible = false
	_meeting._turn(rig, "spine_01", Vector3.RIGHT, _lean + 0.028 * sin(_clock * 2.4) * _look)
	var to_rig := rig.global_transform.affine_inverse() * _props.global_transform
	var head := rig.find_bone("head")
	if head >= 0:
		var p := rig.get_bone_global_pose(head)
		var forward := p.basis * rig.get_bone_global_rest(head).basis.inverse() * Vector3.BACK
		var gaze := to_rig * _attention - p.origin - Vector3.UP * 0.14
		var turn := ShTwoBoneIK.quaternion_from_to(forward, gaze)
		var space := p.basis.orthonormalized().get_rotation_quaternion()
		rig.set_bone_pose_rotation(head, rig.get_bone_pose_rotation(head)
			* Quaternion.IDENTITY.slerp(space.inverse() * turn * space, _look * 0.72))
		_meeting._turn(rig, "head", Vector3.RIGHT, _nod)
		if _shake != 0.0:
			_meeting._turn(rig, "head", Vector3.UP, _shake)
			_meeting._turn(rig, "head", Vector3.BACK, -0.27 * _shake)
	if _grip <= 0.0:
		_contact_offset = Vector3.ZERO
		return
	var upper := rig.find_bone("upperarm_r")
	var forearm := rig.find_bone("lowerarm_r")
	var hand := rig.find_bone("hand_r")
	if mini(upper, mini(forearm, hand)) < 0:
		return
	var palm := ChibiPosePreset.station_palm_offset(rig, &"hand_r")
	var fingers := to_rig.basis * Vector3(0.85, -0.26, -0.29)
	var basis := ShTwoBoneIK.basis_from_forward_up(fingers, to_rig.basis * Vector3.DOWN) * palm.basis.inverse()
	var target := to_rig * _wrist - basis * palm.origin
	var upper_rot := rig.get_bone_pose_rotation(upper)
	var elbow_rot := rig.get_bone_pose_rotation(forearm)
	var hand_rot := rig.get_bone_pose_rotation(hand)
	var solved := ShTwoBoneIK.solve_chain(rig.get_bone_global_pose(upper),
		rig.get_bone_global_pose(forearm), rig.get_bone_global_pose(hand), target,
		to_rig.basis * Vector3(-0.2, -0.86, 0.55), 0.04 * _grip)
	ShTwoBoneIK.apply_chain_to_skeleton(rig, upper, forearm, hand, solved, basis, true)
	# If the seated reach is short, grow the handle to meet the palm. Do not
	# translate the runner or ask the solver to stretch the child's arm.
	var contact := to_rig.affine_inverse() * (rig.get_bone_global_pose(hand) * palm.origin)
	_contact_offset = (contact - _wrist).limit_length(0.12)
	rig.set_bone_pose_rotation(upper, upper_rot.slerp(rig.get_bone_pose_rotation(upper), _grip))
	rig.set_bone_pose_rotation(forearm, elbow_rot.slerp(rig.get_bone_pose_rotation(forearm), _grip))
	rig.set_bone_pose_rotation(hand, hand_rot.slerp(rig.get_bone_pose_rotation(hand), _grip))
	for digit in ["index", "middle", "ring", "pinky"]:
		for joint in 3:
			var bone := rig.find_bone("hand_r_%s_%02d" % [digit, joint + 1])
			if bone >= 0:
				var bend := Quaternion(Vector3.RIGHT, _grip * (0.59 if joint == 1 else 0.41))
				rig.set_bone_pose_rotation(bone, rig.get_bone_pose_rotation(bone) * bend)
