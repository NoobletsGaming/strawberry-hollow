extends RefCounted
## The ink under Chibi's hand is Mum's actual house and clock from lunch.
## One cut on the unfolding crease lets even a small screen read the drawing.

const DURATION := 6.6
const INK_START := 1.36
const INK_END := 2.98

var route: Node
var opening: Node
var meeting: Node
var sheet: Node3D
var _camera: Camera3D
var _old_near := 0.05
var _fallback_left: Array[Node3D] = []
var _weight := 0.0
var _unfold := 0.0
var _point := 0.0
var _focal := Vector3.ZERO
var _yaw := 0.0

func setup(trail: Node) -> void:
	route = trail
	opening = route.opening
	meeting = route.meeting
	sheet = opening.bank._paper
	_camera = opening.sequence_camera
	_old_near = _camera.near
	_camera.near = 0.025
	_yaw = opening.runner.rotation.y
	# Isolated bank fixtures start with a plain three-panel paper. Its first
	# panel is centred to the right of the fold. Pivot it like the printed one.
	var leaf := sheet.get_child(0) as Node3D
	if leaf.get_child(0) is MeshInstance3D and (leaf.get_child(0) as MeshInstance3D).mesh is BoxMesh:
		for part in leaf.get_children():
			if part is Node3D:
				part.position.x -= 0.099
				_fallback_left.append(part)
	advance(0.0, 0.0)

func _beat(t: float, a: float, b: float, c: float, d: float) -> float:
	return smoothstep(a, b, t) * (1.0 - smoothstep(c, d, t))

func advance(delta: float, t: float) -> void:
	var rise := smoothstep(4.88, 5.87, t)
	meeting.time = lerpf(3.6, 2.1, rise)
	opening.adaptive_actor.stage_walk(0.0, delta)
	opening.runner.rotation.y = lerp_angle(_yaw, 0.0, smoothstep(5.15, 6.42, t))
	meeting._fade.color = Color(0, 0, 0, 1.0 - smoothstep(0.0, 0.56, t))
	_weight = _beat(t, 0.38, 1.03, 4.17, 4.87)
	_unfold = _beat(t, 0.85, 1.55, 3.88, 4.41)
	_point = _beat(t, 1.59, 2.05, 2.46, 2.93)
	sheet.visible = t >= 0.53 and t < 4.72
	if sheet.visible:
		_place_sheet(t)
	opening.bank._sync_carried_map()
	if t - delta < 0.79 and t >= 0.79:
		route.sounds.rustle(opening.bank, sheet.global_position)
		route.hints.caption("Folded paper rustles.")
	if t - delta < 2.94 and t >= 2.94:
		route.voice.play(&"question", 0.81, -20.0)
	if t - delta < 4.02 and t >= 4.02:
		route.sounds.rustle(opening.bank, sheet.global_position)
	if t - delta < 4.54 and t >= 4.54:
		route.sounds.cue(&"wing", 0.93)
		route.hints.caption("Pip flutters up.")
	route.guide.read_map(t, delta)
	_shot(t)
	if is_instance_valid(meeting._face):
		var expression := "curious" if t < 1.5 else "sad" if t < 3.62 else "affectionate"
		if meeting._expression != expression:
			meeting._expression = expression
			meeting._face.set_expression(expression)

func _place_sheet(t: float) -> void:
	opening.bank._show_paper(_unfold)
	var forward: Vector3 = -opening.runner.global_basis.z.normalized()
	var right: Vector3 = opening.runner.global_basis.x.normalized()
	var share := smoothstep(2.51, 3.56, t) * (1.0 - smoothstep(3.90, 4.29, t))
	# Turn the marked margin toward Pip. The close lens looks back from her
	# side, clear of Chibi's head even as she leans over the paper.
	var spread := _beat(t, 0.96, 1.50, 3.06, 3.60)
	var normal := Vector3.UP.rotated(right, 0.32 - 0.48 * spread - 0.78 * share + 0.024 * sin(3.2 * t))
	var page := Basis(right, normal, right.cross(normal)).orthonormalized()
	var centre: Vector3 = meeting._seat + forward * (0.128 + 0.079 * _weight + 0.041 * spread + 0.018 * share)
	centre += right * (0.107 * (1.0 - _weight) - 0.014 * share)
	centre.y += 0.244 + 0.111 * _weight + 0.025 * share + 0.006 * sin(t * 4.3)
	sheet.global_transform = Transform3D(page, centre - page * Vector3(0.1485, 0, 0))
	_focal = sheet.to_global(Vector3(0.143, 0.002, 0.060))

func _shot(t: float) -> void:
	var insert := t >= INK_START and t < INK_END
	route.sun.set_closeup(not insert and t < 4.95, t < 4.71)
	if insert:
		var axes := sheet.global_basis
		var move := smoothstep(INK_START, INK_END, t)
		var eye := _focal + axes * Vector3(0.026 - move * 0.023, 0.323 - move * 0.044, -0.148)
		_camera.global_transform = Transform3D(Basis.IDENTITY.looking_at(_focal - eye, -axes.z), eye)
		_camera.fov = 20.5
		return
	var lift := smoothstep(3.96, 5.63, t)
	var follow := smoothstep(4.57, DURATION, t)
	var aim: Vector3 = meeting._seat + Vector3(0.408, 0.482 + 0.51 * lift, -0.021 - 0.38 * lift)
	var eye: Vector3 = meeting._seat + Vector3(0.63 - 0.14 * lift, 0.73 + 0.55 * lift, 1.82 + 0.24 * lift)
	var two := Transform3D(Basis.IDENTITY.looking_at(aim - eye, Vector3.UP), eye)
	var player = opening.adaptive_actor.player
	var spine := Basis(Vector3.RIGHT, float(player._camera_pitch))
	var head: Vector3 = meeting._seat + Vector3(0, 0.85, 0)
	var over := Transform3D(spine, head + spine.z * float(player.camera_arm.spring_length))
	_camera.global_transform = two.interpolate_with(over, follow)
	_camera.fov = lerpf(38.0, float(opening.gameplay_camera.fov), follow)
	if not _camera.current:
		_camera.make_current()

func pose_chibi(rig: Skeleton3D, t: float) -> void:
	var down := _beat(t, 0.21, 0.74, 2.94, 3.65)
	var yes := _beat(t, 3.75, 4.01, 4.04, 4.28)
	var lookup := _beat(t, 4.38, 4.89, 5.28, 5.87)
	meeting._turn(rig, "head", Vector3.RIGHT, down * 0.36 + yes * 0.20 - lookup * 0.21)
	meeting._turn(rig, "head", Vector3.UP, -down * 0.23 + 0.19 * lookup)
	meeting._turn(rig, "spine_01", Vector3.RIGHT, 0.084 * down + 0.19 * _beat(t, 4.79, 5.1, 5.15, 5.76))
	if not sheet.visible:
		return
	var left := Vector3(0.092 - 0.072 * _unfold, -0.003, 0.064)
	var right := Vector3(0.192 + 0.086 * _unfold, -0.003, 0.067)
	right = right.lerp(Vector3(0.165, 0.011, 0.119), _point)
	_hold(rig, "_l", sheet.to_global(left), -1.0)
	_hold(rig, "_r", sheet.to_global(right), 1.0)

func _hold(rig: Skeleton3D, side: String, where: Vector3, sign_side: float) -> void:
	var arm := rig.find_bone("upperarm" + side)
	var fore := rig.find_bone("lowerarm" + side)
	var hand := rig.find_bone("hand" + side)
	if arm < 0 or fore < 0 or hand < 0:
		return
	var to_rig := rig.global_transform.affine_inverse()
	var palm := ChibiPosePreset.station_palm_offset(rig, StringName("hand" + side))
	var axes := to_rig.basis * sheet.global_basis
	var trace := _point if sign_side > 0 else 0.0
	var fingers := axes * Vector3(-0.69 * sign_side, -0.14, -0.68)
	var basis := ShTwoBoneIK.basis_from_forward_up(fingers, axes * Vector3(0, 1.0 - trace * 2.0, 0.19))
	basis *= palm.basis.inverse()
	var wrist := to_rig * where - basis * palm.origin
	var pole: Vector3 = to_rig.basis * opening.runner.global_basis * Vector3(0.68 * sign_side, -0.81, 0.31)
	var result := ShTwoBoneIK.solve_chain(rig.get_bone_global_pose(arm), rig.get_bone_global_pose(fore),
		rig.get_bone_global_pose(hand), wrist, pole, 0.026 * _weight)
	var bones := [arm, fore, hand]
	var prior := [rig.get_bone_pose_rotation(arm), rig.get_bone_pose_rotation(fore), rig.get_bone_pose_rotation(hand)]
	ShTwoBoneIK.apply_chain_to_skeleton(rig, arm, fore, hand, result, basis, true)
	for i in 3:
		rig.set_bone_pose_rotation(bones[i], prior[i].slerp(rig.get_bone_pose_rotation(bones[i]), _weight))

func close() -> void:
	sheet.hide()
	for part in _fallback_left:
		if is_instance_valid(part):
			part.position.x += 0.099
	_fallback_left.clear()
	opening.bank._sync_carried_map()
	_camera.near = _old_near
