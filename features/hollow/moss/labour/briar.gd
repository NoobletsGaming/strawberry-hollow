extends RefCounted
## One performer, carried over from the council. She watches the work
## first and her new friend second, until the little sleeper interrupts.
const RESIDENT := preload("res://features/hollow/council/craft/resident.gd")
const FLAX := preload("res://features/hollow/moss/labour/thread.gd")
const BED := Vector3(15.88, 2.2, -32.1)
const NEST_SIDE := Vector3(16.8, 2.2, -31.75)
const DIRECTION := Vector3(14.95, 2.2, -32.53)
const AT_TWIG := Vector3(7.09, 2.2, -32.37)
const AT_MOSS := Vector3(10.19, 2.2, -33.64)

var actor: RESIDENT
# An optional expression for the idle builder. Walking, carrying and tying
# always use their own poses, even if a neighbour was speaking a moment ago.
var idle_expression := Callable()
var cord: Node3D
var line: FLAX
var _clock := 0.0
var _travel := 0.0
var _offer := 0.35
var _stride := 0.0
var _show_work := 0.0
var _at_side := false
var _take := Vector3.ZERO
var _walk_round := false
var _wandering := false


func setup(builder: Node3D, knot: Node3D, flax: FLAX) -> void:
	actor = builder as RESIDENT
	cord = knot
	line = flax


func begin(beat: StringName, moss: Transform3D, from_chibi: bool) -> void:
	match beat:
		&"pass":
			if not from_chibi:
				_take = AT_MOSS
			else:
				# Meet the open side of the roll, leaving room for both bodies.
				var side := signf(moss.basis.x.dot(actor.position - moss.origin))
				if is_zero_approx(side):
					side = 1.0
				_take = moss * Vector3(side * 0.51, 0.0, -0.27)
				_take.y = 2.20
		&"place":
			_walk_round = actor.position.x < BED.x + 0.11 and actor.position.z > -33.05
			_at_side = actor.position.x >= BED.x + 0.48
		&"arrive", &"weave":
			_walk_round = false


func _pulse(t: float, start: float, peak: float, end: float) -> float:
	return smoothstep(start, peak, t) * (1.0 - smoothstep(peak, end, t))


func _mark(beat: StringName, feet: Vector3, moss: Vector3) -> Vector3:
	match beat:
		&"twig", &"pluck":
			return AT_TWIG
		&"moss":
			return AT_MOSS
		&"lift":
			return Vector3(10.38, 2.2, -34.56)
		&"carry":
			# Walk on her far side, falling back a little when she stops.
			var mark := Vector3(moss.x + 0.30, 2.2, moss.z - 0.79)
			mark.x = clampf(mark.x, 4.1, 15.95)
			mark.z = clampf(mark.z, -35.40 if mark.x > 10.2 else -34.08, -30.1)
			if Vector2(mark.x - moss.x, mark.z - moss.z).length() < 0.63:
				mark.x += 0.46
			return mark
		&"pass":
			return _take
		&"help":
			return DIRECTION
		&"place", &"arrive":
			if _walk_round:
				_walk_round = actor.position.z > -32.96
				return Vector3(minf(15.49, actor.position.x + 0.22), 2.2, -33.12)
			if not _at_side:
				_at_side = actor.position.x >= 17.02
				return Vector3(17.08, 2.2, -33.13)
	var spot := NEST_SIDE
	var away := spot - feet
	away.y = 0
	if away.length() < 0.61:
		spot.x += 0.44
		spot.z -= 0.34
	return spot


func advance(dt: float, beat: StringName, t: float, target: Vector3,
		feet: Vector3, moss: Vector3, chibi_held: bool, delegated: bool) -> void:
	_clock += dt
	var mark := _mark(beat, feet, moss)
	if beat == &"place" and not chibi_held and t < 0.71:
		# Walk the load up to the lip before letting go and circling behind it.
		mark = Vector3(15.12, 2.20, -32.61)
	var moving := mark - actor.position
	moving.y = 0.0
	var trip := moving.length()
	var speed := 1.43
	if beat == &"carry":
		speed = 2.11
	elif beat == &"lift":
		speed = 1.93
	elif beat == &"pass":
		speed = maxf(1.30, trip / maxf(0.18, 0.69 - t))
	elif beat == &"help":
		speed = 1.62
	elif beat in [&"place", &"arrive"]:
		speed = 2.05 if chibi_held or t >= 0.71 or beat == &"arrive" else 1.53
	elif beat in [&"twig", &"moss"]:
		speed = 1.26 + 0.85 * smoothstep(0.54, 2.2, feet.x - actor.position.x)
		if feet.x < actor.position.x - 1.77:
			_wandering = true
		elif feet.x > actor.position.x - 1.08:
			_wandering = false
		if _wandering:
			speed = 0.0
	var step := minf(trip, dt * speed)
	_travel = lerpf(_travel, minf(1.0, step / maxf(0.001, dt * 1.16)), 1.0 - exp(-11.0 * dt))
	_stride += step * 8.7
	var pace := moving.normalized()
	# Give Chibi space when she circles behind Briar or passes her on a turn.
	if trip > 0.1 and beat in [&"twig", &"moss", &"carry", &"pass", &"help"]:
		var free := actor.position - feet
		free.y = 0.0
		var close := 1.0 - smoothstep(0.38, 0.74, free.length())
		if close > 0.0 and free.dot(pace) < 0.0:
			var around := Vector3(-pace.z, 0.0, pace.x)
			if around.dot(free) < 0.0:
				around = -around
			pace = pace.lerp(around, 0.93 * close).normalized()
	actor.position += pace * step
	actor.position.y = 2.20 + absf(sin(_stride)) * 0.018 * _travel
	var eyes := feet + Vector3.UP * 0.87
	var gaze := target
	var tilt := -0.07
	var smile := 0.013
	var caution := -0.31
	var speech := 0.0
	var hand := 0.19
	var clip := &"Walk" if _travel > 0.16 else &"Idle"
	var glance := 0.0
	var heading := target
	var show_work := 0.0
	match beat:
		&"twig", &"moss":
			glance = maxf(1.0 if _wandering else 0.0, _pulse(fposmod(t, 5.1), 1.7, 2.58, 3.7))
			gaze = target.lerp(eyes, glance)
			heading = gaze
			hand += (0.62 + 0.13 * sin(3.1 * t)) * (1.0 - _travel) * (1.0 - glance)
			caution = -0.32 + 0.38 * glance
			smile += 0.17 * glance
		&"pluck", &"lift":
			glance = smoothstep(0.44, 1.18, t)
			gaze = target.lerp(eyes, glance)
			hand = 0.55 - 0.25 * glance
			smile = 0.19 * glance
			tilt = 0.18 * glance
		&"carry":
			heading = moss
			gaze = eyes.lerp(moss, 0.55 + 0.44 * sin(2.31 * t))
			hand = 0.32 + 0.19 * _pulse(fposmod(t, 3.8), 0.6, 1.7, 3.2)
			caution = 0.41
			smile = 0.13
		&"pass":
			gaze = moss
			heading = moss
			clip = &"Walk" if _travel > 0.42 else &"Brace"
			hand = 0.32 + 0.48 * smoothstep(0.14, 0.66, t)
			smile = 0.27
		&"help":
			clip = &"Carry"
			heading = BED
			gaze = BED + Vector3.UP * 0.63
			hand = 0.28
			caution = -0.41
			smile = 0.14
		&"place", &"arrive", &"weave", &"tie", &"settle":
			var working := beat in [&"tie", &"settle"]
			if working and _travel < 0.15:
				clip = &"Pull" if delegated or beat == &"settle" else &"Brace"
				hand = 0.56 + 0.17 * sin(_clock * 5.10)
				if delegated and beat == &"tie":
					var hold := smoothstep(0.02, 0.42, t) * (1.0 - smoothstep(1.84, 2.2, t))
					show_work = hold * (0.69 + 0.31 * sin(6.7 * t - 1.56))
			elif beat == &"arrive":
				gaze = target.lerp(BED + Vector3(0.2, 0.3, -0.36), _pulse(t, 0.25, 0.69, 1.28))
			elif beat == &"weave":
				glance = _pulse(fposmod(t, 4.85), 1.0, 1.9, 3.3)
				gaze = target.lerp(eyes, glance)
			tilt = 0.14 + show_work * 0.086
			smile = 0.23
			caution = -0.21
		&"notice":
			glance = smoothstep(1.34, 2.03, t)
			gaze = target.lerp(eyes, glance)
			heading = gaze
			hand = 0.62 - 0.39 * smoothstep(0.33, 1.51, t)
			smile = 0.11 + 0.45 * smoothstep(0.58, 1.59, t)
			caution = 0.76 - 0.57 * smoothstep(0.69, 1.76, t)
			tilt = 0.26 - 0.43 * glance
		&"laugh":
			var burst := _pulse(t, 0.30, 0.75, 1.61) + 0.82 * _pulse(t, 1.43, 1.89, 2.77)
			speech = burst * (0.65 + 0.35 * sin(19.2 * t))
			tilt = -0.19 + 0.145 * sin(14.1 * t) * burst + 0.33 * smoothstep(2.11, 3.38, t)
			caution = 0.24
			smile = 0.68 + 0.65 * burst
			hand = 0.14 + 0.76 * _pulse(t, 0.13, 0.67, 2.81)
			gaze = eyes.lerp(target, smoothstep(2.14, 3.37, t))
			heading = gaze
		&"rest":
			smile = 0.83
			gaze = eyes if feet.distance_to(actor.position) < 2.13 else BED
			heading = gaze
			tilt = 0.10 * sin(1.25 * t)
			caution = 0.12
			if trip < 0.04 and _travel < 0.06 and idle_expression.is_valid():
				var expression: Dictionary = idle_expression.call()
				if not expression.is_empty():
					gaze = target.lerp(eyes, expression.gaze)
					heading = gaze
					tilt = expression.tilt
					smile = expression.smile
					speech = expression.talk
	var face := heading - actor.position
	face.y = 0.0
	if face.length_squared() < 0.001:
		face = actor.basis.z
	if beat in [&"notice", &"laugh"]:
		# Open her stance towards the room, with her head still turned to
		# Chibi. Both eyes and the small smile stay visible in the two-shot.
		var shared := smoothstep(1.23, 2.09, t) if beat == &"notice" else 1.0
		var across := feet - actor.position
		var audience := across * 0.5 + Vector3(0.13, 0, maxf(2.49, across.length() * 1.05 + 0.64))
		if absf(across.x) < 0.91:
			audience = across * 0.5 + Vector3(-2.0, 0, 1.53)
		var forward := atan2(audience.x, audience.z)
		var gap := angle_difference(forward, atan2(across.x, across.z))
		var stance := Vector3.BACK.rotated(Vector3.UP, forward + clampf(gap, -0.23, 0.23))
		face = face.normalized().lerp(stance, shared)
	# Round the bed facing inward while keeping the cord close.
	if beat == &"place" and not chibi_held:
		face = BED - actor.position
	else:
		face = face.normalized().lerp(pace, _travel)
	if face.length_squared() > 0.001:
		actor.rotation.y = lerp_angle(actor.rotation.y, atan2(face.x, face.z), 1.0 - exp(-8.6 * dt))
	_offer = lerpf(_offer, hand, 1.0 - exp(-8.3 * dt))
	actor.perform(dt, clip, gaze, tilt, smile, caution, _offer, speech)
	if beat == &"laugh":
		for eye in actor._eyes:
			eye.scale.y *= 1.0 - 0.82 * speech
	_show_work = show_work


func _reach(index: int, mitten: Vector3, goal: Vector3, amount: float) -> void:
	var rig := actor.get_skeleton()
	var bone := actor._indices[index]
	var pose := rig.get_bone_global_pose(bone)
	var from := actor._anchors[index].transform * mitten - pose.origin
	var toward := rig.to_local(goal) - pose.origin
	var delta := ShTwoBoneIK.quaternion_from_to(from, toward)
	var turn := Quaternion.IDENTITY.slerp(delta, amount)
	var parent := rig.get_bone_global_pose(rig.get_bone_parent(bone))
	var local := parent.basis.inverse() * Basis(turn) * pose.basis
	rig.set_bone_pose_rotation(bone, local.orthonormalized().get_rotation_quaternion())
	actor._anchors[index].transform = rig.get_bone_global_pose(bone) * actor._rest_inverse[index]


func grip(beat: StringName, t: float, target: Vector3, chibi_held: bool,
		near: Node3D, far: Node3D) -> void:
	# The bundle is already in its final pose for this frame. Fit the
	# original mittens and re-lay the existing reel before drawing its tail.
	var strand := 0.0
	var hold := 0.0
	if beat == &"pass":
		strand = smoothstep(0.36, 0.65, t)
		hold = smoothstep(0.58, 1.05, t)
	elif beat == &"help":
		strand = 1.0
		hold = 1.0
	elif beat == &"place" and not chibi_held:
		strand = 1.0 - smoothstep(0.71, 0.89, t)
		hold = 1.0 - smoothstep(0.63, 0.82, t)
	if hold > 0.001:
		_reach(RESIDENT.Joint.ARM_R, actor._hand, near.global_position, hold)
		_reach(RESIDENT.Joint.ARM_L, actor._hazel.position, far.global_position, hold)
		actor._tie()
	elif _show_work > 0.0:
		_reach(RESIDENT.Joint.ARM_R, actor._hand, line.to_global(target), 0.79 * _show_work)
		actor._tie()
	var held := actor._right.to_global(actor._hand)
	if _show_work > 0.0:
		line.draw_end(held, line.to_global(target), Vector3(0, -0.12 * (1.0 - _show_work), 0.03),
			smoothstep(0.0, 0.18, _show_work), true)
	elif strand > 0.01 and is_instance_valid(cord):
		line.draw_end(held, cord.global_position, Vector3(0, -0.035, 0), strand)
	else:
		line.hide()
