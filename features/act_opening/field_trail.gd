extends Node3D
## The park invitation and the walk to the bank. Survey coordinates are metres.

class FieldPose extends SkeletonModifier3D:
	var field: Node

	func _process_modification_with_delta(_delta: float) -> void:
		if is_instance_valid(field):
			field.apply_pose(get_skeleton())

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
const TRAIL := [
	Vector3(84, 0, 5), Vector3(101, 0, 5), SADDLE - LOG_FORWARD * 4.4 + RIGHT * .55, SADDLE,
	SADDLE + LOG_FORWARD * 1.5 - RIGHT * .31, SADDLE + Vector3(.53,0,-.848) * 5.,
	Vector3(122, 0, -15), Vector3(132, 0, -22), Vector3(145, 0, -23),
	Vector3(151, 0, -38), Vector3(161, 0, -49), Vector3(176, 0, -53),
	Vector3(184, 0, -66), Vector3(198, 0, -77), BANK
]
const CLIMB_SECONDS := 1.8
var opening: Node
var butterfly: Node3D
var invited := false
var inviting := false
var _invite_time := 0.0
var _guide_side := 0.0
var _linger := 0.0
var _backtrack := 0.0
var _glint: MeshInstance3D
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
var _dirt_marks: Array[Node3D] = []

func setup(owner: Node) -> void:
	opening = owner
	butterfly = owner.get_node("Survey/InvitationButterfly") as Node3D
	var rig: Skeleton3D = owner.player_skeleton()
	_build_dirt(rig)
	if rig:
		_visual_pivot = rig.find_parent("VisualPivot") as Node3D
		if _visual_pivot:
			_rest_yaw = _visual_pivot.rotation.y
		var modifier := FieldPose.new()
		modifier.field = self
		rig.add_child(modifier)
	_build_glint()
	_ball = owner.get_node("Survey/Ball") as Node3D
	_build_fence()
	_build_dew()
	reset()

func mini_point(x_cm: float, north_cm: float, height_cm: float) -> Vector3:
	return MINI_ORIGIN + Vector3(x_cm, height_cm, -north_cm) * UNITS_PER_CM

func mini_to_cm(pos: Vector3) -> Vector3:
	var p := (pos - MINI_ORIGIN) / UNITS_PER_CM
	return Vector3(p.x, -p.z, p.y)

func reset() -> void:
	invited = false
	inviting = false
	_invite_time = 0
	_gesture = &""
	_gesture_time = 0
	if is_instance_valid(_ball):
		_ball.position = Vector3(42, 0, 0.5)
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
	for mark in _dirt_marks:
		mark.hide()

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
		_ball.position.x = 42.0 + 0.18 * sin(_time * 0.55)
		_ball.rotation.z = -0.35 * sin(_time * 0.55)
	if _gesture != &"":
		_gesture_time += delta
		if _gesture_time > 1.2:
			_gesture = &""
	if not invited and not inviting and absf(pos.y) < 1.2 and _near_invitation(pos):
		inviting = true
		_invite_time = 0.0
		_guide_side = 0.0
	if invited or inviting:
		_guide(delta, pos)
	else:
		# Keep pace with a player skirting the field. The visitor can
		# then join her from the side without jumping to a later mark.
		var bud := INVITE + Vector3.UP * (1.35 + sin(_time * 2.5) * 0.14)
		var beside := pos + Vector3(3.65, 1.8, 1.1)
		var follow := smoothstep(INVITE.x, TRAIL[0].x - 4.0, pos.x)
		_fly_pos = _fly_pos.move_toward(bud.lerp(beside, follow), delta * 9.0)
	if is_instance_valid(butterfly):
		butterfly.global_position = _fly_pos
		# The surveyed wings are separate paired meshes.
		for wing in butterfly.get_children():
			if wing is MeshInstance3D and str(wing.name) in ["Part002", "Part003", "Part004", "Part005"]:
				var side := -1.0 if (wing as Node3D).position.x < 0 else 1.0
				(wing as Node3D).rotation.z = side * (0.36 + 0.22 * sin(_time * 13.0))
	if is_instance_valid(_glint):
		_glint.visible = sin(_time * 8.0) > 0.93

func _guide(delta: float, pos: Vector3) -> void:
	_invite_time += delta
	if inviting and _invite_time >= 3.2:
		inviting = false
		invited = true
		invitation_count += 1
		objective_visible = true

	var target := _butterfly_target(pos, delta)
	var eye := get_viewport().get_camera_3d()
	# A start on the far trail has no preceding flight. Enter from
	# the path side on the first sample, even if looking back towards
	# the original bud. Later turns always follow a continuous flight.
	if _time <= delta and pos.x >= 80.0 and eye:
		var right := eye.global_basis.x.slide(Vector3.UP).normalized()
		_guide_side = -1.0 if right.dot(target - pos) < 0.0 else 1.0
		_fly_pos = pos + right * (_guide_side * 3.6) + Vector3.UP * 1.55
	var straight := smoothstep(8.0, 14.0, pos.x) * smoothstep(5.4, 9.8, pos.distance_to(SADDLE))
	var velocity: Vector3 = opening.runner.velocity.slide(Vector3.UP)
	# Stay for the first words of the invitation. A few beats after she
	# stops, bank round and wait close again. This never retriggers the cue.
	if invited and velocity.length_squared() < 0.09 and straight > 0.5:
		_linger = minf(2.8, _linger + delta)
	else:
		_linger = maxf(0.0, _linger - 2.0 * delta)
	var hello := 1.0 - smoothstep(3.85, 4.82, _invite_time)
	var visit := maxf(hello, straight * smoothstep(1.48, 2.8, _linger))
	target.y += 0.12 * sin(_time * 3.2) + straight * 0.39
	target += RIGHT * (straight * (0.31 * sin(_time * 1.21) + 0.21 * sin(_time * 0.47)))
	if eye and (straight > 0.0 or hello > 0.0):
		target = _beckon(eye, pos, target, straight, visit)
	if eye and pos.x > 8.0:
		# Clear the lens as the camera comes round on a reversal at the log.
		var gap := eye.global_position.distance_to(target)
		target.y += 1.86 * (1.0 - smoothstep(0.48, 2.52, gap)) * (1.0 - maxf(visit, straight))
	var ease := smoothstep(0.0, 0.86, _invite_time)
	var blend := lerpf(1.0, 1.0 - exp(-delta * 10.5 * ease), maxf(straight, visit))
	var arc := _fly_pos.lerp(target, blend)
	_fly_pos = _fly_pos.move_toward(arc, delta * 10.0)


func _beckon(eye: Camera3D, pos: Vector3, target: Vector3, field: float, visit: float) -> Vector3:
	# A sideways view can lose the entire three-metre lead. Use the
	# shoulder on the path side, shortening the flight across the lens
	# while keeping its depth on a head-on approach.
	var right := eye.global_basis.x.slide(Vector3.UP).normalized()
	var ahead := Vector3.UP.cross(right)
	var course := target - pos
	var across := course.dot(right)
	var depth := course.dot(ahead)
	if _guide_side == 0.0 or (_invite_time > 3.85 and absf(across) > 1.75):
		_guide_side = -1.0 if across < -0.1 else 1.0
	var reach := lerpf(1.37, 2.9, smoothstep(0.0, 2.7, depth))
	var flank := clampf(across, -reach, reach)
	var behind := 1.0 - smoothstep(-1.65, 0.14, depth)
	flank = lerpf(flank, _guide_side * 1.13, behind)
	var way := pos + right * flank + ahead * clampf(depth, 0.26, 3.05)
	way.y = lerpf(pos.y + 1.47 + 0.085 * sin(_time * 3.2), target.y, smoothstep(0.28, 2.4, depth))
	var lead := target.lerp(way, field)
	# Short slanting passes let the hindwings clear the chestnut hair.
	# The dip and rise travel with the runner, including at a sprint.
	var wing := _guide_side * (0.93 + 0.12 * sin(_time * 2.48))
	var hover := pos + right * wing + ahead * (0.34 + 0.14 * cos(_time * 2.48))
	hover.y += 1.44 + 0.095 * sin(_time * 4.67)
	return lead.lerp(hover, visit)


func _near_invitation(pos: Vector3) -> bool:
	if Vector2(pos.x - INVITE.x, pos.z - INVITE.z).length() < 3.5:
		return true
	if pos.x < 80:
		return false
	for i in range(1, TRAIL.size()):
		var a: Vector3 = TRAIL[i - 1]
		var b: Vector3 = TRAIL[i]
		var segment := b - a
		var p := Vector3(pos.x, 0, pos.z)
		var t := clampf((p - a).dot(segment) / segment.length_squared(), 0, 1)
		if p.distance_to(a + segment * t) < 5:
			return true
	return false

func _butterfly_target(pos: Vector3, delta := 0.0) -> Vector3:
	if pos.x < 9 and pos.y > 2.0:
		if _fly_pos.x > 7.5:
			return Vector3(6.7, 2.3, 1.8)
		return Vector3(5.6, 4.3, -2.0)
	if pos.x < 9 and pos.z < 1.0:
		return Vector3(6.7, 2.3, 1.8)
	var route: Array = [Vector3(3, 0, 5), Vector3(65, 0, 5)]
	route.append_array(TRAIL)
	var best := INF
	var nearest := Vector3.ZERO
	var direction := Vector3.RIGHT
	for i in range(1, route.size()):
		var a: Vector3 = route[i - 1]
		var b: Vector3 = route[i]
		var line := b - a
		var t := clampf((Vector3(pos.x, 0, pos.z) - a).dot(line) / line.length_squared(), 0, 1)
		var candidate := a.lerp(b, t)
		var distance := Vector2(pos.x - candidate.x, pos.z - candidate.z).length_squared()
		if distance < best:
			best = distance
			nearest = candidate
			direction = line.normalized()
	var here := pos - SADDLE
	if pos.x > 8.0:
		# A single backward step is often just a better look at the wings.
		# Give her time to change her mind before escorting her home.
		var pace: float = opening.runner.velocity.dot(direction)
		_backtrack = _backtrack + delta if pace < -0.32 else 0.0
		if pace > 0.32:
			_guide_direction = 1.0
		elif _backtrack >= 0.75:
			_guide_direction = -1.0
	if here.length_squared() < 100.:
		var motion: float = opening.runner.velocity.dot(LOG_FORWARD)
		if climbing:
			_guide_direction = _travel
		elif absf(motion) > .28:
			_guide_direction = signf(motion)
		var u := here.dot(LOG_FORWARD)
		var ahead := u + 2.85 * _guide_direction
		if climbing:
			ahead = 3.3 * _guide_direction
		var bend := .52*smoothstep(1.5,4.4,-ahead)-.67*maxf(0.,ahead-.92)
		var flutter := -.64*_guide_direction + .24*sin(_time*1.42)+.13*cos(_time*.61)
		return SADDLE + LOG_FORWARD*ahead + RIGHT*(bend+flutter) + Vector3.UP*1.48
	return nearest + direction * (3.0 * _guide_direction) + Vector3.UP * 1.45

func can_offer_at_window(pos: Vector3) -> bool:
	return invited and pos.distance_to(Vector3(4.2, 3.1, -2.0)) < 1.0

func can_brush(pos: Vector3) -> bool:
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

func _set_dirt() -> void:
	dirt = true
	for mark in _dirt_marks:
		mark.show()

func apply_pose(rig: Skeleton3D) -> void:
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
		var w := smoothstep(0.35, 1.3, _invite_time) * (1.0 - smoothstep(2.5, 3.2, _invite_time))
		var target: Vector3 = opening.runner.global_transform * Vector3(0.35, 1.25, -0.5)
		opening.home._aim(opening.runner, "hand_r", target, w * 0.85)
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

func _build_fence() -> void:
	var body := StaticBody3D.new()
	body.name = "PitchRailCollision"
	add_child(body)
	for entry in [
		[Vector3(42, 0.44, 3), Vector3(62, 0.88, 0.16)],
		[Vector3(42, 0.44, -34), Vector3(62, 0.88, 0.16)],
		[Vector3(11, 0.44, -15.5), Vector3(0.16, 0.88, 37)],
		[Vector3(73, 0.44, -15.5), Vector3(0.16, 0.88, 37)]
	]:
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = entry[1]
		shape.shape = box
		shape.position = entry[0]
		body.add_child(shape)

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

func _build_glint() -> void:
	if not is_instance_valid(butterfly):
		return
	_glint = MeshInstance3D.new()
	_glint.name = "Glint"
	var shape := SphereMesh.new()
	shape.radius = 0.035
	shape.height = 0.07
	_glint.mesh = shape
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("ffe7a0")
	material.emission_enabled = true
	material.emission = Color("ffb447")
	material.emission_energy_multiplier = 1.5
	_glint.material_override = material
	butterfly.add_child(_glint)
	_glint.position = Vector3(0.19, 0.10, 0.02)
	_glint.hide()

func _build_dirt(rig: Skeleton3D) -> void:
	if rig == null:
		return
	var mud := StandardMaterial3D.new()
	mud.albedo_color = Color("92714d")
	var spot := SphereMesh.new()
	spot.radius = 0.5
	spot.height = 1
	spot.radial_segments = 10
	spot.rings = 5
	for bone in ["foot_l", "foot_r", "pelvis"]:
		var index := rig.find_bone(bone)
		if index < 0:
			continue
		var socket := BoneAttachment3D.new()
		rig.add_child(socket)
		socket.bone_name = bone
		var mark := MeshInstance3D.new()
		mark.mesh = spot
		mark.material_override = mud
		socket.add_child(mark)
		mark.position = Vector3(0.04, 0.01, 0.02) if bone != "pelvis" else Vector3(0.12, 0.02, 0.06)
		mark.scale = Vector3(0.10, 0.045, 0.16) if bone != "pelvis" else Vector3(0.12, 0.10, 0.06)
		_dirt_marks.append(mark)
