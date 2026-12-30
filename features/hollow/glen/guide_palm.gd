extends RefCounted
## Chibi offers the back of her left fingers. The scene owns the actor's
## position, input, camera and the visitor. All public landmarks are world-space.

const IK := preload("res://addons/sh_character/pose/sh_two_bone_ik.gd")
const POSE := preload("res://features/character/chibi_pose_preset.gd")
const CHANNELS := ["Happy", "LookLeft", "BrowUpL"]
const DIGITS := ["index", "middle", "ring", "pinky"]
const FOOT_X := 0.026
const FOOT_Z := [0.071, 0.025, -0.024]
# On the fingers she folds her front legs further back than on her wide rail.
const FINGER_X := [0.014,0.020,0.019]
const FINGER_Z := [0.041,0.011,-0.021]
const SKIN_SEARCH := 0.019

var _rig: Skeleton3D
var _adaptive: Node
var _meeting: Node
var _face: Node
var _palm := Transform3D.IDENTITY
var _rest: Array[Transform3D] = []
var _face_prior := {}
var _shoulder := -1
var _elbow := -1
var _wrist := -1
var _head := -1
var _active := false
var _posed := false
var _perch := Transform3D(Basis.IDENTITY, Vector3.INF)
var _gap := INF
var _time := 0.0
var _skin_probes: Array = []
var _skin_points: Array[Vector3] = []

func setup(glen: Node3D) -> void:
	finish()
	_rig = null
	_adaptive = null
	_meeting = null
	_face = null
	_skin_probes.clear()
	_skin_points.clear()
	if not is_instance_valid(glen):
		return
	var opening := glen.get("opening") as Node
	var route := glen.get("route") as Node
	if not is_instance_valid(opening) or not is_instance_valid(route) or not opening.has_method("player_skeleton"):
		return
	_rig = opening.player_skeleton() as Skeleton3D
	_adaptive = opening.get("adaptive_actor") as Node
	_meeting = route.get("meeting") as Node
	if is_instance_valid(_meeting):
		_face = _meeting.get("_face") as Node

## Capture the visible pose without sampling the runner. Only one offer may
## own this helper at a time. The caller has already locked scripted movement.
func begin() -> bool:
	if _active or not is_instance_valid(_rig) or not is_instance_valid(_adaptive) \
			or not _adaptive.has_method("stage_walk") or not is_instance_valid(_meeting) \
			or not _meeting.has_method("_turn"):
		return false
	for bone: String in ["spine_01", "spine_02", "head", "upperarm_l", "lowerarm_l", "hand_l"]:
		if _rig.find_bone(bone) < 0:
			return false
	_shoulder = _rig.find_bone("upperarm_l")
	_elbow = _rig.find_bone("lowerarm_l")
	_wrist = _rig.find_bone("hand_l")
	_head = _rig.find_bone("head")
	_palm = POSE.station_palm_offset(_rig, &"hand_l")
	if _skin_probes.is_empty():
		_bind_skin()
	_rest.clear()
	for i in range(_rig.get_bone_count()):
		_rest.append(_rig.get_bone_pose(i))
	_face_prior.clear()
	if is_instance_valid(_face) and _face.has_method("set_control"):
		var controls: Dictionary = _face.get("_controls")
		for key: String in CHANNELS:
			if controls.has(key):
				_face_prior[key] = controls[key]
	_active = true
	_posed = false
	_time = 0.0
	return true

func _restore_face() -> void:
	if not is_instance_valid(_face) or not _face.has_method("clear_control"):
		return
	for key: String in CHANNELS:
		if _face_prior.has(key):
			_face.set_control(key, _face_prior[key])
		else:
			_face.clear_control(key)
	if _face.has_method("advance_face"):
		_face.advance_face(0.0)

func _restore() -> void:
	if is_instance_valid(_rig) and _rest.size() == _rig.get_bone_count():
		for i in range(_rest.size()):
			_rig.set_bone_pose(i, _rest[i])
	_restore_face()
	_posed = false
	_perch = Transform3D(Basis.IDENTITY, Vector3.INF)
	_gap = INF
	_skin_points.clear()

## Call after the visual pivot has been placed and faced toward the approach.
## lift is 0 with the hand down, 1 with the fingers offered. The hand follows
## an outward arc around the scarf. No physical actor or camera is moved.
func pose(delta: float, lift: float) -> void:
	if not _active or not is_finite(delta) or delta < 0.0 or not is_finite(lift):
		return
	if not is_instance_valid(_rig) or not is_instance_valid(_adaptive) or not is_instance_valid(_meeting):
		if _posed:
			_restore()
		return
	var reach := smoothstep(0.0, 1.0, clampf(lift, 0.0, 1.0))
	if reach <= 0.0:
		if _posed:
			_restore()
		return
	_time = fposmod(_time + delta, 1024.0)
	_adaptive.stage_walk(0.0, delta)
	# Keep the first part of the lift continuous with the pose visible at begin.
	var settle := smoothstep(0.0, 0.22, reach)
	if settle < 1.0 and _rest.size() == _rig.get_bone_count():
		for i in range(_rest.size()):
			_rig.set_bone_pose(i, _rest[i].interpolate_with(_rig.get_bone_pose(i), settle))
	_posed = true
	_meeting._turn(_rig, "spine_01", Vector3.RIGHT, 0.039 * reach)
	_meeting._turn(_rig, "spine_02", Vector3.UP, 0.024 * reach)
	var shoulder := _rig.get_bone_global_pose(_shoulder).origin
	var target := shoulder + Vector3(-0.014, 0.010, 0.241)
	_solve_hand(target, reach)
	var landing := _landing_frame()
	var back := landing.origin
	var eye := _rig.get_bone_global_pose(_head).origin + Vector3.UP * 0.13
	var aim := back + Vector3.UP * 0.040 - eye
	var yaw := clampf(atan2(aim.x, aim.z), -0.71, 0.71)
	var pitch := clampf(atan2(-aim.y, Vector2(aim.x, aim.z).length()), -0.30, 0.41)
	var watch := smoothstep(0.02, 0.70, reach)
	_meeting._turn(_rig, "head", Vector3.UP, 0.67 * yaw * watch)
	_meeting._turn(_rig, "head", Vector3.RIGHT, (pitch - 0.035) * watch)
	_meeting._turn(_rig, "head", Vector3.BACK, -(0.045 + 0.015 * sin(_time * 1.7)) * watch)
	if is_instance_valid(_face) and _face.has_method("set_control"):
		_face.set_control("LookLeft", maxf(yaw, 0.0) * 0.32 * watch)
		_face.set_control("BrowUpL", 0.24 * watch)
		_face.set_control("Happy", 0.62 * watch)
		if _face.has_method("advance_face"):
			_face.advance_face(delta)
	# Follow the solved dorsal surface, including the slight slope of the
	# fingers. The guide faces along the hand toward the wrist. Its head can
	# still look toward Chibi independently of the feet.
	_perch = _rig.global_transform * landing
	_perch.basis = _perch.basis.orthonormalized()
	if _skin_probes.is_empty():
		var toward := (eye_point()-_perch.origin).slide(Vector3.UP)
		if toward.length_squared() < .000001:
			toward = (_rig.global_basis*Vector3.FORWARD).slide(Vector3.UP)
		var forward := toward.normalized()
		_perch.basis = Basis(Vector3.UP.cross(forward),Vector3.UP,forward)

## The imported station frame describes the palm, not the back of the fingers.
## Sample the real skinned surface once in bind space, then follow those same
## vertices through the solved hand pose. This keeps the rail-sized visitor on
## skin even as the wrist and fingers turn.
func _finger_centre(rest: bool) -> Vector3:
	var near := Vector3.ZERO
	var far := Vector3.ZERO
	var count := 0
	for digit: String in ["index", "middle", "ring"]:
		var a := _rig.find_bone("hand_l_%s_01" % digit)
		var b := _rig.find_bone("hand_l_%s_02" % digit)
		if a >= 0 and b >= 0:
			near += (_rig.get_bone_global_rest(a) if rest else _rig.get_bone_global_pose(a)).origin
			far += (_rig.get_bone_global_rest(b) if rest else _rig.get_bone_global_pose(b)).origin
			count += 1
	if count == 0:
		var station := (_rig.get_bone_global_rest(_wrist) if rest else _rig.get_bone_global_pose(_wrist)) * _palm
		return station.origin - station.basis.z.normalized() * 0.025
	return (near / count).lerp(far / count, 0.84)

func _bind_skin() -> void:
	_skin_probes.clear()
	_skin_points.clear()
	var parent := _rig.get_parent()
	if parent == null:
		return
	var station := _rig.get_bone_global_rest(_wrist) * _palm
	var up := -station.basis.y.normalized()
	var forward := station.basis.z.normalized()
	var right := up.cross(forward).normalized()
	var centre := _finger_centre(true)
	var best: Array = []
	var scores: Array[float] = []
	for i in range(6):
		best.append(null)
		scores.append(-INF)
	for child: Node in parent.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		if part.mesh == null or part.skin == null or part.get_node_or_null(part.skeleton) != _rig:
			continue
		var skin := part.skin
		var ids: Array[int] = []
		var bind: Array[Transform3D] = []
		var posed: Array[Transform3D] = []
		var hand: Array[bool] = []
		for slot in range(skin.get_bind_count()):
			var bone := skin.get_bind_bone(slot)
			if bone < 0 and not String(skin.get_bind_name(slot)).is_empty():
				bone = _rig.find_bone(String(skin.get_bind_name(slot)))
			ids.append(bone)
			bind.append(skin.get_bind_pose(slot))
			posed.append(_rig.get_bone_global_rest(bone) * bind[slot] if bone >= 0 else Transform3D.IDENTITY)
			var label := _rig.get_bone_name(bone) if bone >= 0 else ""
			hand.append(label == "hand_l" or label.begins_with("hand_l_"))
		for surface in range(part.mesh.get_surface_count()):
			var arrays := part.mesh.surface_get_arrays(surface)
			if arrays[Mesh.ARRAY_BONES] == null or arrays[Mesh.ARRAY_WEIGHTS] == null:
				continue
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			if vertices.is_empty() or bones.size() != weights.size() or bones.size() % vertices.size() != 0:
				continue
			var stride := roundi(float(bones.size()) / float(vertices.size()))
			for v in range(vertices.size()):
				var hand_weight := 0.0
				for j in range(stride):
					var k := v * stride + j
					var slot := bones[k]
					if slot >= 0 and slot < hand.size() and hand[slot]:
						hand_weight += weights[k]
				if hand_weight < 0.70:
					continue
				var point := Vector3.ZERO
				var total := 0.0
				for j in range(stride):
					var k := v * stride + j
					var slot := bones[k]
					if slot >= 0 and slot < ids.size() and ids[slot] >= 0 and weights[k] > 0.0001:
						point += (posed[slot] * vertices[v]) * weights[k]
						total += weights[k]
				if total < 0.95:
					continue
				point /= total
				var h := (point - centre).dot(up)
				if h < -0.025 or h > 0.04:
					continue
				for toe in range(6):
					var span := float(FINGER_X[toe >> 1])
					var x := -span if toe % 2 == 0 else span
					var delta := point - (centre + right*x + forward*float(FINGER_Z[toe >> 1]))
					var distance := delta.slide(up).length()
					var score := h - distance * 1.05
					if distance > SKIN_SEARCH or score <= scores[toe]:
						continue
					var influences: Array = []
					for j in range(stride):
						var k := v * stride + j
						var slot := bones[k]
						if slot >= 0 and slot < ids.size() and ids[slot] >= 0 and weights[k] > 0.0001:
							influences.append({"bone": ids[slot], "point": bind[slot] * vertices[v], "weight": weights[k] / total})
					best[toe] = influences
					scores[toe] = score
	var found := 0
	for probe in best:
		if probe != null:
			found += 1
	if found >= 4:
		_skin_probes = best

func _landing_frame() -> Transform3D:
	var station := _rig.get_bone_global_pose(_wrist) * _palm
	var up := -station.basis.y.normalized()
	var forward := station.basis.z.normalized()
	var right := up.cross(forward).normalized()
	var centre := _finger_centre(false)
	_skin_points.clear()
	var points: Array[Vector3] = []
	for i in range(6):
		var point := Vector3.ZERO
		if i >= _skin_probes.size() or _skin_probes[i] == null:
			_skin_points.append(Vector3.INF)
			continue
		for influence: Dictionary in _skin_probes[i]:
			point += (_rig.get_bone_global_pose(int(influence.bone)) * (influence.point as Vector3)) * float(influence.weight)
		points.append(point)
		_skin_points.append(_rig.to_global(point))
	if points.size() >= 4:
		# Fit y = a*x + b*z + c in the hand's dorsal frame. The plane
		# follows the actual knuckles instead of staying horizontal to the world.
		var mean := Vector3.ZERO
		var coords: Array[Vector3] = []
		for point: Vector3 in points:
			var d := point - centre
			var c := Vector3(d.dot(right), d.dot(up), d.dot(forward))
			coords.append(c)
			mean += c
		mean /= float(coords.size())
		var xx := 0.0
		var zz := 0.0
		var xz := 0.0
		var xy := 0.0
		var zy := 0.0
		for c: Vector3 in coords:
			var d := c - mean
			xx += d.x * d.x
			zz += d.z * d.z
			xz += d.x * d.z
			xy += d.x * d.y
			zy += d.z * d.y
		var det := xx * zz - xz * xz
		if det > 0.0000000001:
			var a := clampf((xy * zz - zy * xz) / det, -0.40, 0.40)
			var b := clampf((zy * xx - xy * xz) / det, -0.40, 0.40)
			var height := mean.y - a * mean.x - b * mean.z
			var normal := (up - right * a - forward * b).normalized()
			var origin := centre + up * height
			var high := 0.0
			for point: Vector3 in points:
				high = maxf(high, (point - origin).dot(normal))
			origin += normal * maxf(0.0004, high * 0.32)
			var z := forward.slide(normal).normalized()
			return Transform3D(Basis(normal.cross(z).normalized(), normal, z), origin)
	# A skeleton without a bound skin still has a useful knuckle fallback.
	return Transform3D(Basis(right, up, forward), centre + up * 0.010)

func _solve_hand(target: Vector3, reach: float) -> void:
	var current := _rig.get_bone_global_pose(_wrist) * _palm
	# The station frame's +Y points out of the palm. Aim it down so its
	# opposite side is the level landing surface.
	var fingers := Vector3(-0.18, -0.045, 1.0)
	var desired := Transform3D(IK.basis_from_forward_up(fingers, Vector3.DOWN), target)
	var contact := current.interpolate_with(desired, reach)
	contact.origin += Vector3(0.028, 0.014, 0.035) * sin(PI * reach)
	var axes := (contact.basis * _palm.basis.inverse()).orthonormalized()
	var wrist_target := contact.origin - axes * _palm.origin
	var solved := IK.solve_chain(_rig.get_bone_global_pose(_shoulder), _rig.get_bone_global_pose(_elbow),
		_rig.get_bone_global_pose(_wrist), wrist_target, Vector3(0.62, -0.97, -0.33), 0.014 * reach)
	var bones := [_shoulder, _elbow, _wrist]
	var before := [_rig.get_bone_pose_rotation(_shoulder), _rig.get_bone_pose_rotation(_elbow),
		_rig.get_bone_pose_rotation(_wrist)]
	var before_pos := _rig.get_bone_pose_position(_shoulder)
	IK.apply_chain_to_skeleton(_rig, _shoulder, _elbow, _wrist, solved, axes, true)
	var engage := smoothstep(0.0, 0.13, reach)
	for i in range(3):
		_rig.set_bone_pose_rotation(bones[i], before[i].slerp(_rig.get_bone_pose_rotation(bones[i]), engage))
	_rig.set_bone_pose_position(_shoulder, before_pos.lerp(_rig.get_bone_pose_position(_shoulder), engage))
	# Almost straight fingers provide a small, quiet landing surface.
	for digit: String in DIGITS:
		for joint in range(2):
			var id := _rig.find_bone("hand_l_%s_%02d" % [digit, joint + 1])
			if id >= 0:
				_rig.set_bone_pose_rotation(id, _rig.get_bone_pose_rotation(id) * Quaternion(Vector3.RIGHT, 0.045 * reach))
	_gap = (_rig.get_bone_global_pose(_wrist) * _palm).origin.distance_to(contact.origin)

## A world-space contact frame. +Z points back along the fingers. Before the
## offer begins, and after finish(), its origin is infinite.
func perch() -> Transform3D:
	return _perch

func eye_point() -> Vector3:
	if not is_instance_valid(_rig) or _head < 0 or _head >= _rig.get_bone_count():
		return Vector3.INF
	return _rig.to_global(_rig.get_bone_global_pose(_head).origin + Vector3.UP * 0.13)

func gap() -> float:
	return _gap

## World-space skinned vertex at each toe. INF leaves that toe in the
## ordinary rail pose when a model lacks skin weights for the fingers.
func skin_point(index: int) -> Vector3:
	return _skin_points[index] if index >= 0 and index < _skin_points.size() else Vector3.INF

## Largest distance of the sampled skin from the fitted landing plane.
func skin_error() -> float:
	if not _perch.origin.is_finite():
		return INF
	var error := 0.0
	var found := false
	for point: Vector3 in _skin_points:
		if point.is_finite():
			error = maxf(error, absf((point - _perch.origin).dot(_perch.basis.y)))
			found = true
	return error if found else INF

func active() -> bool:
	return _active

## Safe on cancellation and repeated calls. Does not unlock the runner.
func finish() -> void:
	if _posed:
		_restore()
	_active = false
	_rest.clear()
	_face_prior.clear()
	_perch = Transform3D(Basis.IDENTITY, Vector3.INF)
	_gap = INF
	_time = 0.0
