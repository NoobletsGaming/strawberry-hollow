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
const INVITE := Vector3(65, 0, 5)
const TRAIL := [
	Vector3(84, 0, 5), Vector3(101, 0, 5), Vector3(115, 0, -2),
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
var _invite_origin := Vector3.ZERO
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
var _climb_from := Vector3.ZERO
var _climb_to := Vector3.ZERO
var _log_side := 0
var _dirt_marks: Array[Node3D] = []

func setup(owner: Node) -> void:
	opening = owner
	butterfly = owner.get_node("Survey/InvitationButterfly") as Node3D
	var rig: Skeleton3D = owner.player_skeleton()
	_build_dirt(rig)
	if rig:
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
	var log_offset := pos - LOG
	var along := log_offset.dot(LOG_FORWARD)
	var across := absf(log_offset.dot(Vector3(0.447214, 0, 0.894427)))
	if absf(along) < 3.5 and across < 1.6:
		if absf(along) > 1.7:
			var side := 1 if along > 0 else -1
			if _log_side != 0 and side != _log_side:
				log_count += 1
				_set_dirt()
			_log_side = side
	else:
		_log_side = 0
	if is_instance_valid(_ball):
		_ball.position.x = 42.0 + 0.18 * sin(_time * 0.55)
		_ball.rotation.z = -0.35 * sin(_time * 0.55)
	if _gesture != &"":
		_gesture_time += delta
		if _gesture_time > 1.2:
			_gesture = &""
	if not invited and not inviting and absf(pos.y) < 1.2 and _near_invitation(pos):
		inviting = true
		_invite_time = 0
		_invite_origin = opening.runner.global_transform * Vector3(0.35, 1.25, -0.65)
		# A player who cuts across the field can still meet the visitor on the trail.
		if _fly_pos.distance_to(_invite_origin) > 18:
			_fly_pos = _invite_origin + Vector3(2, 0.5, 0)
	if inviting:
		_invite_time += delta
		var u := clampf(_invite_time / 3.2, 0, 1)
		var orbit := Vector3(sin(u * TAU * 2.0) * 0.48, sin(u * TAU * 4.0) * 0.19, 0)
		var close := smoothstep(0.0, 0.48, u) * (1.0 - smoothstep(0.78, 1.0, u))
		_fly_pos = _fly_pos.lerp(_invite_origin + orbit + Vector3.UP * 0.12, minf(1, delta * 9.0) * close)
		if u >= 1:
			inviting = false
			invited = true
			invitation_count += 1
			objective_visible = true
	elif not invited:
		_fly_pos = INVITE + Vector3.UP * (1.35 + sin(_time * 2.5) * 0.14)
	else:
		var target := _butterfly_target(pos)
		target.y += sin(_time * 3.2) * 0.12
		_fly_pos = _fly_pos.move_toward(target, delta * 10.0)
	if is_instance_valid(butterfly):
		butterfly.global_position = _fly_pos
		# The surveyed wings are separate paired meshes.
		for wing in butterfly.get_children():
			if wing is MeshInstance3D and str(wing.name) in ["Part002", "Part003", "Part004", "Part005"]:
				var side := -1.0 if (wing as Node3D).position.x < 0 else 1.0
				(wing as Node3D).rotation.z = side * (0.36 + 0.22 * sin(_time * 13.0))
	if is_instance_valid(_glint):
		_glint.visible = sin(_time * 8.0) > 0.93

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

func _butterfly_target(pos: Vector3) -> Vector3:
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
	if climbing or Vector2(pos.x - LOG.x, pos.z - LOG.z).length() < 2.5:
		return LOG + Vector3.UP * 0.95
	return nearest + direction * 3.0 + Vector3.UP * 1.45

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
	var offset := pos - LOG
	return not climbing and absf(pos.y) < 1.1 and absf(offset.dot(LOG_FORWARD)) < 1.7 \
		and absf(offset.dot(Vector3(0.447214, 0, 0.894427))) < 1.35

func begin_climb(pos: Vector3) -> bool:
	if not can_climb(pos):
		return false
	var side := 1.0 if (pos - LOG).dot(LOG_FORWARD) >= 0 else -1.0
	_climb_from = pos
	_climb_to = LOG - LOG_FORWARD * side * 1.65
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
	# Raise the capsule above the bark while the knee crosses its crown.
	var over := sin(PI * u)
	pos.y = lerpf(_climb_from.y, _climb_to.y, u) + 0.85 * over
	opening._place_scripted_runner(pos, _climb_to, delta)
	if t >= 1:
		climbing = false
		log_count += 1
		_log_side = 1 if (_climb_to - LOG).dot(LOG_FORWARD) > 0 else -1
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
		var w := smoothstep(0.08, 0.38, t) * (1.0 - smoothstep(0.62, 0.9, t))
		var contact := LOG + Vector3.UP * 0.72
		opening.home._aim(opening.runner, "hand_r", contact, w * 0.9)
		for bone in ["thigh_r", "calf_r"]:
			var idx := rig.find_bone(bone)
			if idx >= 0:
				var angle := -0.6 if bone == "thigh_r" else 0.8
				var rest := rig.get_bone_global_rest(idx).basis.get_rotation_quaternion()
				rig.set_bone_pose_rotation(idx, rig.get_bone_pose_rotation(idx)
					* Quaternion((rest.inverse() * Vector3.RIGHT).normalized(), angle * w))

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
