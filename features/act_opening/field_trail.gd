extends Node3D
## The park invitation and the walk to the bank. Survey coordinates are metres.

class FieldPose extends SkeletonModifier3D:
	var field: Node

	func _process_modification_with_delta(_delta: float) -> void:
		if is_instance_valid(field):
			var rig := get_skeleton()
			field.apply_pose(rig)
			field.sample_ball_feet(rig)
			if is_instance_valid(field.opening) and is_instance_valid(field.opening.footfalls):
				field.opening.footfalls.sample_ankles(rig)

const BUTTERFLY_GESTURE := preload("res://features/character/finishes/butterfly_pose.gd")
const MINI_ORIGIN := Vector3(1200, 0, 1200)
const UNITS_PER_CM := 0.2
const BANK := Vector3(211, 0, -79)
const LOG := Vector3(115, 0, -2)
const LOG_FORWARD := Vector3(0.894427, 0, -0.447214)
# A single frame for the saddle, approach, scuff checks and guidance.
const RIGHT := Vector3(0.447214, 0, 0.894427)
const SADDLE := LOG - RIGHT * 0.62
const SKEW := 0.16
const INVITE := Vector3(65, 0, 5)
# Chibi faces +Z in the skeleton's rest frame.
const NOSE_IN_HEAD := Vector3(0.006, 0.085, 0.188)
const TRAIL := [
	Vector3(84, 0, 5), Vector3(101, 0, 5), SADDLE - LOG_FORWARD * 4.4 + RIGHT * .55, SADDLE,
	SADDLE + LOG_FORWARD * 1.5 - RIGHT * .31, SADDLE + Vector3(.53,0,-.848) * 5.,
	Vector3(122, 0, -15), Vector3(132, 0, -22), Vector3(145, 0, -23),
	Vector3(151, 0, -38), Vector3(161, 0, -49), Vector3(176, 0, -53),
	Vector3(184, 0, -66), Vector3(198, 0, -77), BANK
]
const CLIMB_SECONDS := 1.8
const BALL_MOTION := preload("res://features/act_opening/ball_motion.gd")
const PITCH := preload("res://levels/act_i/sunlit_hollow/pitch.gd")
const BUTTERFLY := preload("res://features/act_opening/butterfly_model.gd")
const CROSSING_LOG := preload("res://features/act_opening/crossing_log.gd")
var ball_motion := BALL_MOTION.new()
var kickabout := preload("res://features/hollow/park/kickabout.gd").new()
var _pitch_view := preload("res://features/hollow/park/ball_view.gd").new()
var _pitch_player: ChibiPlayer
var _returning := false
var _invitation_start := Vector3.ZERO
var _invitation_nose := Vector3.ZERO
var _invitation_camera_start := Transform3D.IDENTITY
var _invitation_camera_fov := 59.0
var _log_seen := false
var _log_visit_time := -1.0
var _log_approach := Vector3.ZERO
var _ball_kick_time := -1.0
var opening: Node
var butterfly: Node3D
var invited := false
var inviting := false
var _invite_time := 0.0
var _approach_yaw := 0.
var _turn_toward_verge := false
var _guide_side := 0.0
var _linger := 0.0
var _backtrack := 0.0
var _butterfly_model: Node3D
var _rig: Skeleton3D
var _head_bone := -1
var _fallback_log: Node3D
var _ball: Node3D
var _dew: MeshInstance3D
var _gesture: StringName = &""
var _gesture_time := 0.0
var invitation_count := 0
var objective_visible := false
var climbing := false
var climb_time := 0.0
var log_count := 0
var dirt := false
var _time := 0.0
var _fly_pos := INVITE + Vector3.UP * 1.35
# Local pose samples from the project's Chibi mantle, crest and hop.
# SkeletonModifier3D blends out to the ordinary walk on each bank.
var _mantle: Array = []
var _bones := PackedInt32Array()
var _sample := 0.0
var _travel := 1.0
var _climb_from := Vector3.ZERO
var _climb_to := Vector3.ZERO
var _visual_pivot: Node3D
var _rest_yaw := 0.0
var _arrival_yaw := 0.0
var _turn_offset := 0.0
var _log_side := 0
var _over_log := false
var _guide_direction := 1.0
var _wear := preload("res://features/character/finishes/character_wear.gd").new()

func setup(owner: Node) -> void:
	opening = owner
	if owner.get("adaptive_actor"):
		_pitch_player = owner.adaptive_actor.player as ChibiPlayer
		if _pitch_player:
			process_priority = _pitch_player.process_priority + 1
	butterfly = owner.get_node("Survey/InvitationButterfly") as Node3D
	var rig: Skeleton3D = owner.player_skeleton()
	_rig = rig
	ball_motion.bind_feet(owner.runner, rig)
	kickabout.spare.bind_feet(owner.runner, rig)
	kickabout.hit.connect(owner.footfalls.sounds.ball)
	if rig:
		owner.stage.ball_motion.bind_feet(owner.runner, rig)
		_head_bone = rig.find_bone("head")
	_build_dirt(rig)
	if rig:
		_visual_pivot = rig.find_parent("VisualPivot") as Node3D
		if _visual_pivot:
			_rest_yaw = _visual_pivot.rotation.y
		var modifier := FieldPose.new()
		modifier.field = self
		rig.add_child(modifier)
	if is_instance_valid(butterfly):
		for part in butterfly.get_children():
			if part is Node3D:
				part.hide()
		_butterfly_model = BUTTERFLY.new()
		_butterfly_model.name = "ButterflyModel"
		_butterfly_model.scale = Vector3.ONE * 0.46
		butterfly.add_child(_butterfly_model)
	_ball = owner.get_node("Survey/Ball") as Node3D
	var bark := owner.get_node_or_null("Survey/Log/Trunk/Bark") as Node3D
	if bark:
		# The detailed woodland takes over when ready. In the meantime the
		# crossing still has bark, end grain and moss instead of a bare capsule.
		bark.hide()
		_fallback_log = CROSSING_LOG.new()
		_fallback_log.name = "CrossingLog"
		add_child(_fallback_log)
		_fallback_log.call("build", SADDLE, RIGHT.rotated(Vector3.UP, SKEW))
	_build_dew()
	reset()

func _process(_delta: float) -> void:
	if is_instance_valid(_pitch_player) and is_instance_valid(opening):
		if opening.phase == &"departed" and not inviting and not climbing:
			_pitch_view.frame(_pitch_player, self, _delta)
		elif _pitch_view._previous_feet.is_finite():
			_pitch_view.release(_pitch_player)
	if not is_instance_valid(_fallback_log) or not is_instance_valid(opening):
		return
	var wood := opening.get_node_or_null("SunlitHollow")
	_fallback_log.visible = not wood or not bool(wood.get("backdrop"))

func mini_point(x_cm: float, north_cm: float, height_cm: float) -> Vector3:
	return MINI_ORIGIN + Vector3(x_cm, height_cm, -north_cm) * UNITS_PER_CM

func mini_to_cm(pos: Vector3) -> Vector3:
	var p := (pos - MINI_ORIGIN) / UNITS_PER_CM
	return Vector3(p.x, -p.z, p.y)

func reset() -> void:
	_pitch_view.reset()
	_ball_kick_time = -1.0
	invited = false
	inviting = false
	_invite_time = 0
	_gesture = &""
	_gesture_time = 0
	if is_instance_valid(_ball):
		_ball.position = Vector3(42, 0, 0.5)
	ball_motion.reset(Vector3(42, 0, 0.5))
	kickabout.reset()
	_returning = false
	_invitation_start = Vector3.ZERO
	_invitation_nose = Vector3.ZERO
	_log_seen = false
	_log_visit_time = -1.0
	_log_approach = Vector3.ZERO
	_ball_kick_time = -1.0
	invitation_count = 0
	objective_visible = false
	climbing = false
	climb_time = 0
	_log_side = 0
	_over_log = false
	_guide_direction = 1.0
	_guide_side = 0.0
	_linger = 0.0
	_backtrack = 0.0
	log_count = 0
	dirt = false
	_time = 0
	_fly_pos = INVITE + Vector3.UP * 1.35
	if is_instance_valid(butterfly):
		butterfly.global_position = _fly_pos
		butterfly.visible = true
		butterfly.rotation = Vector3.ZERO
	if _wear:
		_wear.set_dusty(false)
		_wear.set_slipped(false)

## The butterfly follows the route back to the garden when the player turns home.
func advance(delta: float, pos: Vector3) -> void:
	_time += delta
	# A normal jump over the trunk also leaves a lasting scuff.
	var log_offset := pos - SADDLE
	var along := log_offset.dot(LOG_FORWARD.rotated(Vector3.UP, SKEW))
	var across := absf(log_offset.dot(RIGHT.rotated(Vector3.UP, SKEW)))
	if absf(along) < 3.5 and across < 1.6:
		if absf(along) < .33 and pos.y > .38:
			_over_log = true
		elif absf(along) > .43:
			var side := 1 if along > 0 else -1
			if _over_log and _log_side == -side:
				log_count += 1
				_set_dirt()
			_log_side = side
			_over_log = false
	else:
		_log_side = 0
		_over_log = false
	if is_instance_valid(_ball):
		var movement: Vector3 = opening.runner.velocity if absf(pos.y) < 0.8 else Vector3.ZERO
		var kicks := ball_motion.kick_count+kickabout.spare.kick_count
		var visual := _ball.get_node_or_null("Pitch football/Leather ball") as Node3D
		var other := _ball.get_node_or_null("../PracticeFootball") as Node3D
		var centre_y := visual.global_position.y if visual else pos.y+BALL_MOTION.RADIUS
		var practice_y := other.global_position.y if other else pos.y+BALL_MOTION.RADIUS
		kickabout.advance(ball_motion,delta,pos,movement,centre_y,practice_y)
		if ball_motion.kick_count+kickabout.spare.kick_count > kicks:
			_ball_kick_time = 0.0
		elif _ball_kick_time >= 0:
			_ball_kick_time += delta
			if _ball_kick_time > 0.7:
				_ball_kick_time = -1.0
		_ball.position = ball_motion.position
		if visual:
			visual.basis = ball_motion.orientation
	if _gesture != &"":
		_gesture_time += delta
		if _gesture_time > 1.2:
			_gesture = &""
	if not invited and not inviting and absf(pos.y) < 1.2 and _near_invitation(pos):
		inviting = true
		_invite_time = 0.0
		_guide_side = 0.0
		var actor: Node3D = opening.runner
		_approach_yaw = actor.rotation.y
		_turn_toward_verge = pos.x<67.5 and pos.z>3.75 and pos.z<6.02 and absf(angle_difference(_approach_yaw,PI))<2.52
		_invitation_nose = _nose_contact(actor)
		_invitation_start = _fly_pos
		# A shortcut may first reveal the visitor far away. Cut to its approach
		# from the edge of the shot before the cinematic starts.
		if _invitation_start.distance_to(_invitation_nose) > 7.0:
			_invitation_start = _invitation_nose + actor.global_basis.x * 3.5 + Vector3.UP * 0.8
		var eye := get_viewport().get_camera_3d()
		if eye:
			_invitation_camera_start = eye.global_transform
			_invitation_camera_fov = eye.fov
	if invited or inviting:
		if inviting and _turn_toward_verge:
			# Follow the visitor towards the flowers. The pitch, the open
			# gate and the actual forked cherry stay together behind her.
			var t:=_invite_time+delta
			var turn:=smoothstep(.04,.81,t)*(1.-smoothstep(2.68,3.19,t))
			opening.runner.rotation.y=lerp_angle(_approach_yaw,PI,turn)
		if inviting and _invite_time < 2.3:
			_invitation_nose = _nose_contact(opening.runner)
		_guide(delta, pos)
	else:
		# Keep pace with a player skirting the field. The visitor can
		# then join her from the side without jumping to a later mark.
		var bud := INVITE + Vector3.UP * (1.35 + sin(_time * 2.5) * 0.14)
		var beside := pos + Vector3(3.65, 1.8, 1.1)
		var follow := smoothstep(INVITE.x, TRAIL[0].x - 4.0, pos.x)
		_fly_pos = _fly_pos.move_toward(bud.lerp(beside, follow), delta * 9.0)
	if is_instance_valid(butterfly):
		var direction := _fly_pos - butterfly.global_position
		butterfly.global_position = _fly_pos
		direction.y = 0
		if inviting and _invite_time >= 0.8 and _invite_time <= 2.15 and _head_bone >= 0:
			var head := _rig.global_transform * _rig.get_bone_global_pose(_head_bone)
			var front := head.basis * Vector3.BACK
			butterfly.rotation.y = atan2(-front.x, -front.z)
		elif direction.length_squared() > 0.000025:
			var yaw := atan2(-direction.x, -direction.z)
			butterfly.rotation.y = lerp_angle(butterfly.rotation.y, yaw, minf(1.0, delta * 4.0))
		if is_instance_valid(_butterfly_model):
			var nose_rest := inviting and _invite_time > 0.85 and _invite_time < 2.15
			var time := _time
			if inviting:
				# Keep one broad wing in view as she reaches, regardless
				# of the time it took her to walk across the playing field.
				var flutter := smoothstep(2.14,2.38,_invite_time)*(1.-smoothstep(2.74,3.12,_invite_time))
				var wing := (PI*.5+10.*(_invite_time-2.52))
				time+=angle_difference(_time*13.,wing)*flutter/13.
				butterfly.rotation.y = lerp_angle(butterfly.rotation.y, PI+.655, flutter)
			_butterfly_model.call("pose", time, nose_rest or log_perching())

func _nose_contact(actor: Node3D) -> Vector3:
	if is_instance_valid(_rig) and _head_bone >= 0:
		# Skeleton modifiers are applied during the render pass. Predict the
		# upward look here too, so the landing point follows the visible nose.
		var head := _rig.global_transform * _rig.get_bone_global_pose(_head_bone)
		var point := head * NOSE_IN_HEAD
		if inviting:
			var w := smoothstep(0.55, 1.15, _invite_time) * (1.0 - smoothstep(2.16, 2.9, _invite_time))
			var tilt := Basis(_rig.global_basis.x.normalized(), -0.32 * w)
			point = head.origin + tilt * (point - head.origin)
		return point
	return actor.global_transform * Vector3(0, 1.15, -0.31)

func _guide(delta: float, pos: Vector3) -> void:
	_invite_time += delta
	if inviting:
		# The first visit lands on the nose, holds for the reaction and flies
		# to a real perch. It works even when Chibi arrived at a sprint.
		var approach := smoothstep(0.0, 0.85, _invite_time)
		var lift := smoothstep(2.15, 2.52, _invite_time)
		var depart := smoothstep(2.63, 3.2, _invite_time)
		var perch := _route_perch(pos)
		_fly_pos = _invitation_start.lerp(_invitation_nose, approach)
		_fly_pos.y += sin(PI * approach) * 0.48
		# One small pause just beyond her fingertips lets her follow the
		# flutter with her hand before it leads her to the first perch.
		var hover: Vector3 = opening.runner.global_transform * Vector3(-.055,.874,-.54)
		_fly_pos = _fly_pos.lerp(hover, lift)
		_fly_pos.y += sin(PI*lift)*.078 + sin(16.*(_invite_time-2.5))*.013*lift
		_fly_pos = _fly_pos.lerp(perch, depart)
		_fly_pos.y += sin(PI * depart) * 0.24
		if _invite_time >= 3.2:
			inviting = false
			invited = true
			invitation_count += 1
			objective_visible = true
		return
	var perch := _route_perch(pos)
	var flat_gap := Vector2(_fly_pos.x - pos.x, _fly_pos.z - pos.z).length()
	var route_gap := _distance_to_route(pos)
	# When Chibi strays or turns home, the visitor comes back to meet her.
	# Once she reaches the route again it resumes the same forward perches.
	if flat_gap > 6.5 or route_gap > 4.0:
		_returning = true
	if _returning:
		var movement: Vector3 = opening.runner.velocity
		movement.y = 0
		var side := Vector3.RIGHT
		if movement.length_squared() > 0.1:
			side = Vector3.UP.cross(movement.normalized()) * 0.62
		var visitor := pos + Vector3.UP * 1.42 + side
		_fly_pos = _fly_pos.move_toward(visitor, delta * 9.0)
		if _fly_pos.distance_to(visitor) < 0.32 and route_gap < 3.7:
			_returning = false
		elif _fly_pos.distance_to(visitor) < 0.32 and opening.runner.velocity.length_squared() < 0.1:
			# Wait at the detour until Chibi heads back towards the route.
			_fly_pos.y += sin(_time * 4.3) * 0.02
	else:
		# Land on bare bark to the side of the crossing. The perch belongs to the
		# wood, so it stays put when the player turns or stops walking.
		var offset := pos - SADDLE
		var along := offset.dot(LOG_FORWARD)
		var across := absf(offset.dot(RIGHT))
		if not _log_seen and along > -7.0 and along < -1.8 and across < 2.6:
			_log_seen = true
			_log_visit_time = 0.0
			_log_approach = _fly_pos
		if _log_visit_time >= 0.0:
			if along < -8.0 or route_gap > 4.0:
				_log_visit_time = -1.0
				_returning = true
				return
			_log_visit_time += delta
			var land := smoothstep(0.0, 0.68, _log_visit_time)
			var lift := maxf(smoothstep(1.65, 2.55, _log_visit_time), smoothstep(0.0, 2.0, along))
			_fly_pos = _log_approach.lerp(_log_perch_point(), land)
			_fly_pos.y += sin(PI * land) * 0.22
			_fly_pos = _fly_pos.lerp(perch, lift)
			_fly_pos.y += sin(PI * lift) * 0.27
			if lift >= 0.999:
				_log_visit_time = -1.0
			return
		perch.y += sin(_time * 3.2) * 0.09
		_fly_pos = _fly_pos.move_toward(perch, delta * 9.0)

func _log_perch_point() -> Vector3:
	# At profile z=1.72 the bare crown is about 0.768 m high. Leave room
	# for the underside of the butterfly's body to rest on that surface.
	return SADDLE + RIGHT.rotated(Vector3.UP, SKEW) * 1.72 \
		+ LOG_FORWARD.rotated(Vector3.UP, SKEW) * -0.054 + Vector3.UP * 0.78

## The shared wing animation can fold while the visitor rests on the bark.
func log_perching() -> bool:
	return _log_visit_time >= 0.68 and _log_visit_time <= 1.65

## A point a fixed distance along the authored path. Its position depends on
## the terrain and Chibi's progress, never the camera's orientation.
func _route_perch(pos: Vector3) -> Vector3:
	if _log_seen:
		var offset := pos - SADDLE
		var along := offset.dot(LOG_FORWARD)
		if along > -6.5 and along < 1.5 and absf(offset.dot(RIGHT)) < 2.6:
			return SADDLE + LOG_FORWARD * 2.5 + Vector3.UP * 1.45
	var route: Array = [Vector3(3, 0, 5), Vector3(14, 0, 5),
		Vector3(40, 0, 5), INVITE]
	route.append_array(TRAIL)
	var flat := Vector3(pos.x, 0, pos.z)
	var best := INF
	var index := 1
	var nearest := route[0] as Vector3
	for i in range(1, route.size()):
		var a: Vector3 = route[i - 1]
		var b: Vector3 = route[i]
		var segment := b - a
		var u := clampf((flat - a).dot(segment) / segment.length_squared(), 0, 1)
		var point := a.lerp(b, u)
		var distance := flat.distance_squared_to(point)
		if distance < best:
			best = distance
			index = i
			nearest = point
	var remaining := 3.35
	while index < route.size():
		var end: Vector3 = route[index]
		var span := nearest.distance_to(end)
		if span > remaining:
			nearest = nearest.move_toward(end, remaining)
			break
		remaining -= span
		nearest = end
		index += 1
	return nearest + Vector3.UP * 1.45

func _distance_to_route(pos: Vector3) -> float:
	var route: Array = [Vector3(3, 0, 5), INVITE]
	route.append_array(TRAIL)
	var flat := Vector3(pos.x, 0, pos.z)
	var best := INF
	for i in range(1, route.size()):
		var a: Vector3 = route[i - 1]
		var b: Vector3 = route[i]
		var line := b - a
		var u := clampf((flat - a).dot(line) / line.length_squared(), 0, 1)
		best = minf(best, flat.distance_to(a + line * u))
	return best

func update_invitation_camera(camera: Camera3D) -> void:
	if not inviting or not is_instance_valid(opening.runner):
		return
	var actor: Node3D = opening.runner
	var focus := _nose_contact(actor) + Vector3.UP * 0.025 - actor.global_basis.x * 0.035
	# Keep the approach in the frame as the lens comes around her shoulder.
	focus += (_fly_pos - focus).limit_length(0.32) * (1.0 - smoothstep(0.40, 0.86, _invite_time))
	var reach := smoothstep(1.79, 2.44, _invite_time)
	# The first mark reads her face. Drift out and a little lower as the
	# butterfly rises so her reaching hand has clear sky over the rail.
	var eye: Vector3 = actor.global_transform * Vector3(1.412, .935, -1.236).lerp(Vector3(1.044,.782,-1.623),reach)
	var close := smoothstep(0.0, .765, _invite_time) * (1.0 - smoothstep(2.525, 3.2, _invite_time))
	var frame := actor.global_position + Vector3.UP * .676 + actor.global_basis.z * -.192
	focus = focus.lerp(frame,.748)
	focus = focus.lerp(actor.global_transform * Vector3(.0,.708,-.936),reach)
	# An arc keeps the lens out of her head and torso when she approaches
	# with her back to the camera. Linear interpolation cuts through her.
	camera.global_position = _orbit_eye(_invitation_camera_start.origin, eye,
		actor.global_position, close)
	var original_basis := _invitation_camera_start.basis.orthonormalized()
	var direction := (focus - camera.global_position).normalized()
	var close_basis := Basis.looking_at(direction, Vector3.UP)
	camera.global_basis = original_basis.slerp(close_basis, close)
	camera.fov = lerpf(_invitation_camera_fov, lerpf(46.9,58.,reach), close)
	camera.make_current()

static func _orbit_eye(start: Vector3, end: Vector3, pivot: Vector3, weight: float) -> Vector3:
	var a := start - pivot
	var b := end - pivot
	var angle := lerp_angle(atan2(a.x, a.z), atan2(b.x, b.z), weight)
	var radius := lerpf(Vector2(a.x, a.z).length(), Vector2(b.x, b.z).length(), weight)
	radius += maxf(0.0, 0.95 - radius) * sin(PI * weight)
	return pivot + Vector3(sin(angle) * radius, lerpf(a.y, b.y, weight), cos(angle) * radius)

func _near_invitation(pos: Vector3) -> bool:
	# The practice ball is just inside the butterfly's radius. The timber
	# rail separates the playing field from the flowering tree on the path.
	if pos.z >= 3.0 and Vector2(pos.x - INVITE.x, pos.z - INVITE.z).length() < 3.5:
		return true
	return pos.x >= 80 and _distance_to_route(pos) < 5.0

func can_offer_at_window(pos: Vector3) -> bool:
	return invited and pos.distance_to(Vector3(4.2, 3.1, -2.0)) < 1.0

# Walking through a ball still kicks it. When Chibi stops alongside one,
# a short, intentional strike also works with a key, a pad or a tap.
func kick_target(pos: Vector3) -> BALL_MOTION:
	if inviting or climbing or absf(pos.y) > .3 or absf(opening.runner.velocity.y) > .8:
		return null
	var target: BALL_MOTION
	var closest := .48 * .48
	for ball: BALL_MOTION in [ball_motion, kickabout.spare]:
		var delta := ball.position - Vector3(pos.x, 0., pos.z)
		var gap := delta.length_squared()
		if gap > closest or not ball.can_strike():
			continue
		if (pos.z - 3.) * (ball.position.z - 3.) < 0. and absf(pos.x - PITCH.ENTRANCE_X) > PITCH.ENTRANCE_HALF_WIDTH - .15:
			continue
		target = ball
		closest = gap
	return target

func kick_from_rest() -> bool:
	var actor: CharacterBody3D = opening.runner
	var pos := actor.global_position
	var ball := kick_target(pos)
	if not ball:
		return false
	var aim := ball.position - Vector3(pos.x, 0., pos.z)
	var side := "r" if aim.dot(actor.global_basis.x) >= 0. else "l"
	if aim.length_squared() < .0025:
		aim = -actor.global_basis.z
	actor.rotation.y = atan2(-aim.x, -aim.z)
	ball.strike(aim, 5.6, side)
	kickabout.hit.emit(&"kick", ball.position, ball.velocity.length())
	_ball_kick_time = 0.0
	return true

func can_brush(pos: Vector3) -> bool:
	if absf(pos.x - PITCH.ENTRANCE_X) < PITCH.ENTRANCE_HALF_WIDTH - .12:
		return false
	return absf(pos.y) < 0.7 and pos.x > 11 and pos.x < 73 and absf(pos.z - 3.8) < 0.65

func can_inspect_dew(pos: Vector3) -> bool:
	return pos.distance_to(Vector3(161.8, 0.1, -48.5)) < 1.15

func gesture(kind: StringName) -> void:
	_gesture = kind
	_gesture_time = 0

func can_climb(pos: Vector3) -> bool:
	var offset := pos - SADDLE
	return not climbing and absf(pos.y) < 1.1 and absf(offset.dot(LOG_FORWARD)) < 1.7 \
		and absf(offset.dot(RIGHT)) < .86

func begin_climb(pos: Vector3) -> bool:
	if not can_climb(pos):
		return false
	var side := 1.0 if (pos - SADDLE).dot(LOG_FORWARD) >= 0 else -1.0
	_travel = -side
	_over_log = false
	if _mantle.is_empty():
		var source := "res://levels/act_i/sunlit_hollow/heartwood/mantle.bin"
		var file := FileAccess.open(source, FileAccess.READ)
		if file:
			var data: Array = file.get_var()
			var rig: Skeleton3D = opening.player_skeleton()
			if rig:
				for bone in data[0]:
					_bones.append(rig.find_bone(bone))
				_mantle = data[1]
		else:
			push_error("Missing crossing animation at " + source)
	_sample = 0.
	# The visible travel heading can still be turning relative to the motor.
	# Keep that heading on entry and finish turning before the palms plant.
	if _visual_pivot:
		_arrival_yaw = opening.runner.rotation.y + angle_difference(_rest_yaw, _visual_pivot.rotation.y)
	_climb_from = pos
	_climb_to = SADDLE - LOG_FORWARD * side * 1.59
	if side < 0.0:
		_climb_to -= RIGHT * .32
	_climb_to.y = 0.12
	climb_time = 0
	climbing = true
	return true

## Called while the opening owns the runner for the climb.
func advance_climb(delta: float) -> bool:
	if not climbing:
		return true
	climb_time = minf(CLIMB_SECONDS, climb_time + delta)
	var t := climb_time / CLIMB_SECONDS
	var u := smoothstep(0, 1, t)
	var pos := _climb_from.lerp(_climb_to, u)
	# Ease off-centre starts through the worn wood, keeping both endpoints.
	var correction := SADDLE - (_climb_from + _climb_to) * .5
	correction.y = 0
	pos += correction * (4.0 * u * (1.0 - u))
	# Raise the capsule above the bark while the knee crosses its crown.
	var over := sin(PI * u)
	pos.y = lerpf(_climb_from.y, _climb_to.y, u) + 0.53 * over
	var gaze := _climb_to
	if not _mantle.is_empty():
		var normal := LOG_FORWARD.rotated(Vector3.UP, SKEW) * _travel
		var sideways := RIGHT.rotated(Vector3.UP, SKEW)
		# Preserve a small lateral variation across the usable saddle. Longer
		# approaches get an actual walk-in before the hands take the weight.
		var lane := clampf((_climb_from-SADDLE).dot(sideways)*.34,-.14,.14)
		var pivot := SADDLE + sideways*lane
		var entry := pivot - normal*.672
		var run := entry-_climb_from
		run.y = 0.
		var gather := lerpf(.13,.281,smoothstep(.18,1.32,run.length()))
		_sample = 20.*minf(1.,t/gather) + 76.*clampf((t-gather)/(.61-gather),0.,1.) + 61.*maxf(0.,(t-.61)/.39)
		var index := int(_sample)
		var delta_pose: Vector3 = _mantle[index][0].lerp(_mantle[index+1][0],_sample-index)
		var anchor := pivot + normal*delta_pose.x
		var launch := smoothstep(0.,gather,t)
		# The sampled hop leaves the crest at 96 and touches down at 123.
		# Distribute the extra reach only while airborne. Hold the landing.
		var leap := smoothstep(96.,123.,_sample)
		pos = _climb_from.lerp(entry,launch) if t < gather else anchor
		pos += (_climb_to - pivot - normal*.642)*leap
		if _sample>=123.:pos = _climb_to
		pos.y = lerpf(_climb_from.y,delta_pose.y+.014-.013*leap,launch)
		gaze = pos + normal
		if run.length()>.2 and run.dot(normal)>.0:
			gaze = pos + run.normalized().slerp(normal,smoothstep(gather*.37,gather,t))
	opening._place_scripted_runner(pos, gaze, delta)
	if _visual_pivot and not _mantle.is_empty():
		if climb_time <= delta:
			_turn_offset = angle_difference(opening.runner.rotation.y, _arrival_yaw)
		_visual_pivot.rotation.y = _rest_yaw + _turn_offset * (1.0 - smoothstep(0.0, 18.0, _sample))
	if t >= 1:
		climbing = false
		log_count += 1
		_log_side = 1 if (_climb_to - SADDLE).dot(LOG_FORWARD) > 0 else -1
		_set_dirt()
	return not climbing

func at_slip(pos: Vector3) -> bool:
	return invited and not climbing and pos.x >= BANK.x - 0.4 and absf(pos.z - BANK.z) < 2.0 and absf(pos.y) < 1.5

func clear_invitation() -> void:
	objective_visible = false
	if is_instance_valid(butterfly):
		butterfly.hide()

func restore_invited() -> void:
	invited = true
	inviting = false
	invitation_count = 1
	objective_visible = true
	_fly_pos = _route_perch(Vector3(3, 0, 5))
	if is_instance_valid(butterfly):
		butterfly.global_position = _fly_pos
		butterfly.show()

func _set_dirt() -> void:
	dirt = true
	if _wear:
		_wear.set_dusty(true)

func mark_sleeve() -> void:
	if _wear:
		_wear.set_slipped(true)

func sample_ball_feet(rig: Skeleton3D) -> void:
	if not is_instance_valid(opening):
		return
	if opening.phase == &"wait":
		opening.stage.ball_motion.sample_feet(rig)
	elif opening.phase == &"departed":
		ball_motion.sample_feet(rig)
		kickabout.spare.sample_feet(rig)

func apply_pose(rig: Skeleton3D) -> void:
	var motion = opening.stage.ball_motion if opening.phase == &"wait" else ball_motion
	if opening.phase==&"departed" and absf(kickabout.spare.swing_angle)>absf(motion.swing_angle):
		motion=kickabout.spare
	if absf(motion.swing_angle) > 0.001 and opening.phase in [&"wait", &"departed"]:
		var side: String = motion.swing_side
		var swing: float = motion.swing_angle
		opening.home._turn(opening.runner, "thigh_" + side, Vector3.RIGHT, swing)
		opening.home._turn(opening.runner, "calf_" + side, Vector3.RIGHT, -0.42 * swing)
		# Transfer the upper body toward the supporting leg as the toe drives
		# through. This opens a view of the ball beside the silhouette. The
		# pelvis and leg chain stay untouched so the sampled contact is unchanged.
		if not inviting and not climbing and _gesture == &"":
			var balance := smoothstep(.04, .60, -swing)
			if balance > 0.:
				var sign_ := 1. if side == "r" else -1.
				var support := "l" if side == "r" else "r"
				opening.home._turn(opening.runner, "spine_01", Vector3.BACK, sign_ * .22 * balance)
				opening.home._turn(opening.runner, "spine_01", Vector3.RIGHT, .08 * balance)
				opening.home._turn(opening.runner, "spine_01", Vector3.UP, sign_ * .10 * balance)
				opening.home._turn(opening.runner, "upperarm_" + support, Vector3.BACK, -sign_ * .22 * balance)
				opening.home._turn(opening.runner, "upperarm_" + side, Vector3.BACK, sign_ * .10 * balance)
	if _gesture != &"":
		var w := smoothstep(0, 0.3, _gesture_time) * (1.0 - smoothstep(0.8, 1.2, _gesture_time))
		if _gesture == &"rail":
			var target := Vector3(opening.runner.global_position.x, 0.85, 3.0)
			opening.home._aim(opening.runner, "hand_r", target, w * 0.8)
		elif _gesture == &"dew":
			opening.home._aim(opening.runner, "hand_r", Vector3(162.5, 0.7, -48.5), w * 0.5)
		elif _gesture == &"window":
			opening.home._aim(opening.runner, "hand_r", Vector3(4.85, 4.25, -2), w * 0.85)
	if inviting:
		# Let the nose landing read without a hand hiding the face.
		var w := smoothstep(0.55, 1.15, _invite_time) * (1.0 - smoothstep(2.16, 2.9, _invite_time))
		opening.home._turn(opening.runner, "head", Vector3.RIGHT, -0.32 * w)
		opening.home._turn(opening.runner, "head", Vector3.FORWARD, -0.13 * w)
		BUTTERFLY_GESTURE.apply(rig, _invite_time, _fly_pos, angle_difference(_approach_yaw,PI) if _turn_toward_verge else 0.)
	if climbing:
		var t := climb_time / CLIMB_SECONDS
		if not _mantle.is_empty():
			var i := int(_sample)
			var blend := smoothstep(12.,24.,_sample)*(1.-smoothstep(130.,155.,_sample))
			for j in _bones.size():
				var idx := _bones[j]
				if idx < 0:continue
				var a: Transform3D = _mantle[i][2][j]
				var b: Transform3D = _mantle[i+1][2][j]
				var pose := a.interpolate_with(b,_sample-i)
				rig.set_bone_pose(idx,rig.get_bone_pose(idx).interpolate_with(pose,blend))
			# The travel costume has a different cuff and sole profile from
			# the motion source. Apply offsets only during weight bearing.
			var hold := smoothstep(26.,32.,_sample)*(1.-smoothstep(56.,61.,_sample))
			# Contact envelope in the source clip's sample space. The left
			# hand lands first. Keep the fingertips on the bark through push-off.
			if _sample>24. and _sample<62.:
				var lane := clampf((_climb_from-SADDLE).dot(RIGHT.rotated(Vector3.UP,SKEW))*.34,-.14,.14)
				var slope := (-.082-lane*_travel)*(.022 if _travel>0. else .035)
				var reach := smoothstep(24.,26.6,_sample)*(1.-smoothstep(27.4,30.,_sample))
				var flex := smoothstep(28.,31.,_sample)*(1.-smoothstep(32.,35.,_sample))
				var press := smoothstep(32.,35.,_sample)*(1.-smoothstep(36.,40.,_sample))
				var release := smoothstep(55.,58.5,_sample)*(1.-smoothstep(58.8,61.,_sample))
				var crossfall := smoothstep(.075,.14,-lane*_travel)
				var left := hold*((.059 if _travel>0. else .055)+slope)
				if _travel<0.:
					left += (.005*crossfall-.010*smoothstep(-.07,.138,lane*_travel))*smoothstep(27.,31.,_sample)
				# The first fingertips skim the high edge before the palm
				# rolls flat, especially when stepping in from the side.
				var skim := smoothstep(24.,25.8,_sample)*(1.-smoothstep(26.6,28.5,_sample))
				left += skim*(.004+.006*crossfall)
				left += (.018+maxf(0.,slope))*reach-.014*flex+.007*press+.013*release
				left -= .005*smoothstep(46.,49.,_sample)*(1.-smoothstep(50.,54.,_sample))
				var right := hold*((.021 if _travel>0. else .003)+minf(.001,slope*.65))
				right += hold*(.005*crossfall+.003*smoothstep(-.067,.14,lane*_travel))
				right += (.013 if _travel>0. else .004)*release
				_lift_joint(rig,"hand_l",left+.0023*hold)
				# On the outer return lane the right palm meets the
				# lower edge of the arched grain.
				if _travel<0.:right-=.004*hold*smoothstep(.045,.14,-lane)
				_lift_joint(rig,"hand_r",right)
			if _sample>61. and _sample<67.:
				var toe := smoothstep(61.,63.5,_sample)*(1.-smoothstep(64.,66.5,_sample))
				_lift_joint(rig,"foot_l",toe*(.027 if _travel>0. else .023))
			# Step onto the crest, settle both soles, then peel away.
			if _sample>68. and _sample<99.:
				var step := smoothstep(68.,70.8,_sample)*(1.-smoothstep(72.,74.5,_sample))
				var plant := smoothstep(73.,76.,_sample)*(1.-smoothstep(95.,98.,_sample))
				_lift_joint(rig,"foot_l",plant*(.004 if _travel>0. else .007))
				var outside := smoothstep(.045,.14,-(_climb_from-SADDLE).dot(RIGHT.rotated(Vector3.UP,SKEW))*.34) if _travel<0. else 0.
				_lift_joint(rig,"foot_r",step*(.019 if _travel>0. else .012)-plant*(.014+.004*outside))
			# The incoming walk can be on either foot. During the gather
			# keep the visible shoe clear of the soil, then release the
			# correction before the hands bear weight.
			if _sample<24. or _sample>=121.:
				for side in ["l","r"]:
					var name_: String = "foot_"+side
					var foot := rig.global_transform*rig.get_bone_global_pose(rig.find_bone(name_))
					var shoe := foot*rig.get_bone_global_rest(rig.find_bone(name_)).affine_inverse()
					var centre: Vector3 = shoe*(rig.get_bone_global_rest(rig.find_bone(name_)).origin+Vector3(0,-.018,.038))
					var base := centre.y-Vector3(.095*shoe.basis.x.y,.065*shoe.basis.y.y,.16*shoe.basis.z.y).length()
					if _sample<24.:
						var gather := lerpf(.52,1.,smoothstep(0.,7.,_sample))*(1.-smoothstep(20.,24.,_sample))
						_lift_joint(rig,name_,clampf(.014-base,0.,.065)*gather)
					else:
						var plant := smoothstep(121.,122.1,_sample)*(1.-smoothstep(145.,157.,_sample))
						_lift_joint(rig,name_,clampf(.013-base,-.06,.05)*plant)
			return
		var w := smoothstep(0.08, 0.38, t) * (1.0 - smoothstep(0.62, 0.9, t))
		var contact := SADDLE + Vector3.UP * 0.57
		opening.home._aim(opening.runner, "hand_r", contact, w * 0.9)
		for bone in ["thigh_r", "calf_r"]:
			var idx := rig.find_bone(bone)
			if idx >= 0:
				var angle := -0.6 if bone == "thigh_r" else 0.8
				var rest := rig.get_bone_global_rest(idx).basis.get_rotation_quaternion()
				rig.set_bone_pose_rotation(idx, rig.get_bone_pose_rotation(idx)
					* Quaternion((rest.inverse() * Vector3.RIGHT).normalized(), angle * w))

func _lift_joint(rig: Skeleton3D, label: String, offset: float) -> void:
	var bone := rig.find_bone(label)
	var parent := rig.global_transform * rig.get_bone_global_pose(rig.get_bone_parent(bone))
	rig.set_bone_pose_position(bone,rig.get_bone_pose_position(bone)+parent.basis.inverse()*Vector3.UP*offset)

func _build_dew() -> void:
	_dew = MeshInstance3D.new()
	var drop := SphereMesh.new()
	drop.radius = 0.035
	drop.height = 0.09
	_dew.mesh = drop
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("a8d5c2")
	mat.metallic = 0.35
	mat.roughness = 0.15
	_dew.material_override = mat
	add_child(_dew)
	_dew.position = Vector3(162.5, 0.7, -48.5)

func _build_dirt(rig: Skeleton3D) -> void:
	_wear.setup(rig)
