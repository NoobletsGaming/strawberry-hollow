extends RefCounted
## Expressive, per-character sprout acting. Pose values are cumulative rotations
## in head axes; each joint receives only the difference from its parent.

const POSE_DATA: JSON = preload("res://features/character/tuft_poses.json")
const BONE_COUNT := 7
const SPRING_RATE := 28.0
const SPRING_DAMPING := 19.0
const MAX_STEP := 1.0 / 120.0
const MAX_ELAPSED := 0.25
const CROWN_CENTER := Vector3(0.0, 0.94, -0.06)
const CROWN_RADII := Vector3(0.300, 0.294, 0.294)
const GOGGLE_LEFT := Vector3(-0.086, 1.11, 0.125)
const GOGGLE_RIGHT := Vector3(0.086, 1.11, 0.125)
const GOGGLE_RADII := Vector3(0.086, 0.072, 0.066)

# Legacy rigs have only ahoge_01; preserve their original small movements.
# Vector components are pitch and roll in skeleton axes, in radians.
const LEGACY_POSES := {
	"neutral": Vector2.ZERO,
	"happy": Vector2(-0.04, -0.14), "excited": Vector2(-0.07, -0.25),
	"frightened": Vector2(-0.03, -0.18), "worried": Vector2(0.06, 0.23),
	"sad": Vector2(0.07, 0.30), "curious": Vector2(-0.02, -0.22),
	"confused": Vector2(0.04, 0.10), "embarrassed": Vector2(0.04, 0.25),
	"angry": Vector2(-0.07, -0.30), "determined": Vector2(-0.05, -0.20),
	"sleepy": Vector2(0.08, 0.60), "surprised": Vector2(-0.06, -0.40),
	"mischievous": Vector2(-0.02, -0.18), "affectionate": Vector2(0.02, -0.08),
	"disappointed": Vector2(0.07, 0.35), "relieved": Vector2(0.01, 0.07),
}

var _skeleton: Skeleton3D
var _head := -1
var _bones: Array[int] = []
var _tip_local := Vector3.ZERO
var _head_rest := Transform3D.IDENTITY
var _rolls := PackedFloat32Array()
var _velocities := PackedFloat32Array()
var _from_rolls := PackedFloat32Array()
var _legacy_angle := Vector2.ZERO
var _legacy_velocity := Vector2.ZERO
var _active_emotion := "neutral"
var _face_emotion := "neutral"
var _manual_emotion := ""
var _follow_face := true
var _intensity := 1.0
var _emotion_time := 1.0
var _clock := 0.0
var _rng := RandomNumberGenerator.new()
var _next_flick := 2.0
var _flick_start := -1.0
var _flick_sign := 1.0
var _attention: WeakRef
var _nearby: WeakRef
var _scan_after := 0.0
var _attention_angle := Vector2.ZERO
var _collision_weight := 1.0


func _init() -> void:
	_rolls.resize(BONE_COUNT)
	_velocities.resize(BONE_COUNT)
	_from_rolls.resize(BONE_COUNT)
	_rng.randomize()
	_next_flick = _rng.randf_range(1.8, 3.5)


func bind_skeleton(skeleton: Skeleton3D) -> void:
	_skeleton = skeleton
	_bones.clear()
	_head = -1
	_tip_local = Vector3.ZERO
	if skeleton == null:
		return
	_head = skeleton.find_bone("head")
	for i in BONE_COUNT:
		var bone := skeleton.find_bone("ahoge_%02d" % (i + 1))
		if bone < 0 or (i > 0 and skeleton.get_bone_parent(bone) != _bones[i - 1]):
			break
		_bones.append(bone)
	# Do not try to distribute a seven-joint pose over an incomplete rig.
	if _bones.size() > 1 and _bones.size() != BONE_COUNT:
		_bones.resize(1)
	if _head >= 0:
		_head_rest = skeleton.get_bone_global_rest(_head)
	if _bones.size() == BONE_COUNT:
		var last := skeleton.get_bone_global_rest(_bones.back())
		var previous := skeleton.get_bone_global_rest(_bones[BONE_COUNT - 2])
		_tip_local = last.basis.inverse() * (last.origin - previous.origin) * 0.7
	reset()


func reset() -> void:
	_rolls.fill(0.0)
	_velocities.fill(0.0)
	_from_rolls.fill(0.0)
	_legacy_angle = Vector2.ZERO
	_legacy_velocity = Vector2.ZERO
	_active_emotion = "neutral"
	_face_emotion = "neutral"
	_manual_emotion = ""
	_emotion_time = 1.0
	_clock = 0.0
	_flick_start = -1.0
	_next_flick = _rng.randf_range(1.8, 3.5)
	_nearby = null
	_scan_after = 0.0
	_attention_angle = Vector2.ZERO
	_collision_weight = 1.0


## A manual choice is independent of face animation until explicitly cleared.
func set_emotion(name: String, intensity: float = 1.0) -> bool:
	var mood := _canonical_emotion(name)
	if not POSE_DATA.data.has(mood) or not is_finite(intensity):
		return false
	_manual_emotion = mood
	_intensity = clampf(intensity, 0.0, 1.0)
	_change_emotion(mood, true)
	return true


func clear_emotion_override() -> void:
	_manual_emotion = ""
	if _follow_face:
		_change_emotion(_face_emotion)


## Disabling follow freezes the current mood until an independent choice is made.
func set_follow_face(enabled: bool) -> void:
	_follow_face = enabled
	if enabled and _manual_emotion.is_empty():
		_change_emotion(_face_emotion)


func is_following_face() -> bool:
	return _follow_face and _manual_emotion.is_empty()


## Called by the presenter after face reactions have been resolved.
func follow_face_expression(name: String) -> void:
	var mood := _canonical_emotion(name)
	_face_emotion = mood if POSE_DATA.data.has(mood) else "neutral"
	if is_following_face():
		_change_emotion(_face_emotion)


func set_intensity(value: float) -> bool:
	if not is_finite(value):
		return false
	_intensity = clampf(value, 0.0, 1.0)
	return true


func get_intensity() -> float:
	return _intensity


func get_emotion() -> String:
	return _active_emotion


func get_chain_size() -> int:
	return _bones.size()


## 1 means the full intended pose was used; less means the proxy limited it.
func get_collision_weight() -> float:
	return _collision_weight


func get_rolls_degrees() -> PackedFloat32Array:
	return _rolls.duplicate()


func get_legacy_angle() -> Vector2:
	return _legacy_angle


func set_attention_target(target: Node3D) -> void:
	_attention = weakref(target) if target != null else null


func _canonical_emotion(name: String) -> String:
	var key := name.strip_edges().to_lower().replace("_", "").replace(" ", "")
	match key:
		"scared", "fear", "g": return "frightened"
		"surprise": return "surprised"
		"e": return "worried"
		"f": return "sad"
		"h": return "happy"
	return key


func _change_emotion(mood: String, retrigger := false) -> void:
	if mood == _active_emotion and not retrigger:
		return
	_from_rolls = _rolls.duplicate()
	_active_emotion = mood
	_emotion_time = 0.0
	_flick_start = -1.0


## Update springs on the resolved movement tick. The parent adapter continues to
## own the movement spring, so intensity never disables wind/stride response.
func update(delta: float) -> void:
	if not is_finite(delta):
		return
	var elapsed := minf(maxf(delta, 0.0), MAX_ELAPSED)
	if elapsed <= 0.0:
		return
	var steps := maxi(1, ceili(elapsed / MAX_STEP))
	var step := elapsed / float(steps)
	for _step in steps:
		_emotion_time += step
		_clock += step
		_update_attention(step)
		if _bones.size() == BONE_COUNT:
			_update_flick()
			for i in BONE_COUNT:
				var target := _animated_roll(i)
				var acceleration := (target - _rolls[i]) * SPRING_RATE * SPRING_RATE - _velocities[i] * SPRING_DAMPING
				_velocities[i] += acceleration * step
				_rolls[i] += _velocities[i] * step
		else:
			var target: Vector2 = LEGACY_POSES.get(_active_emotion, Vector2.ZERO) * _intensity
			match _active_emotion:
				"excited":
					target.y += 0.20 * sin(_emotion_time * TAU * 3.5) * _intensity
					target.x += 0.04 * sin(_emotion_time * TAU * 3.5 + PI * 0.5) * _intensity
				"frightened":
					target.y += 0.09 * sin(_emotion_time * TAU * 6.0) * _intensity
					target.x += 0.035 * sin(_emotion_time * TAU * 5.0) * _intensity
				"confused": target.y += 0.20 * sin(_emotion_time * TAU * 0.85) * _intensity
				"happy": target.y -= 0.16 * (0.5 - 0.5 * cos(_emotion_time * TAU * 1.4)) * _intensity
			var acceleration := (target - _legacy_angle) * 22.0 * 22.0 - _legacy_velocity * 14.0
			_legacy_velocity += acceleration * step
			_legacy_angle += _legacy_velocity * step


func _update_flick() -> void:
	if _active_emotion != "neutral":
		return
	if _flick_start < 0.0 and _clock >= _next_flick:
		_flick_start = _clock
		_flick_sign = -1.0 if _rng.randf() < 0.5 else 1.0
	if _flick_start >= 0.0 and _clock - _flick_start > 0.52:
		_flick_start = -1.0
		_next_flick = _clock + _rng.randf_range(2.2, 4.5)


func _animated_roll(index: int) -> float:
	var target := _pose_roll(_active_emotion, index)
	var t := _emotion_time
	if _active_emotion == "frightened":
		# Tiny intake, sudden upright alarm, trembling, folding to hide, then
		# a cautious peek. The later peeks repeat while fear is held.
		var alarm := _pose_roll("surprised", index)
		if t < 0.06:
			target = lerpf(_from_rolls[index], -alarm * 0.08, smoothstep(0.0, 0.06, t))
		elif t < 0.22:
			target = lerpf(-alarm * 0.08, alarm, smoothstep(0.06, 0.22, t))
		elif t < 0.43:
			target = alarm
		elif t < 0.90:
			target = lerpf(alarm, target, smoothstep(0.43, 0.90, t))
		else:
			var cycle := fposmod(t - 0.90, 3.4)
			var peek := smoothstep(1.35, 1.70, cycle) * (1.0 - smoothstep(2.45, 2.95, cycle))
			target = lerpf(target, _pose_roll("curious", index), peek * 0.70)
		if t >= 0.14 and t < 0.72:
			target += sin(t * TAU * 7.0 + index * 0.2) * (2.0 + index * 0.55) * _intensity
	else:
		# Anticipation and a slight overshoot feed the same spring used for
		# settling; changes from any current mood remain continuous.
		if t < 0.08:
			target = lerpf(_from_rolls[index], _from_rolls[index] - (target - _from_rolls[index]) * 0.12, smoothstep(0.0, 0.08, t))
		elif t < 0.25:
			var anticipation := _from_rolls[index] - (target - _from_rolls[index]) * 0.12
			target = lerpf(anticipation, target * 1.10, smoothstep(0.08, 0.25, t))
	match _active_emotion:
		"excited": target += sin(t * TAU * 3.7 - index * 0.13) * (6.0 + index * 1.8) * _intensity
		"happy": target += sin(t * TAU * 1.35 - index * 0.16) * (2.5 + index * 0.8) * _intensity
		"neutral":
			if _flick_start >= 0.0:
				var flick_time := _clock - _flick_start
				var envelope := sin(PI * clampf(flick_time / 0.52, 0.0, 1.0))
				target += _flick_sign * sin(flick_time * TAU * 2.8 - index * 0.15) * envelope * (2.0 + index * 1.4) * _intensity
	return target


func _pose_roll(mood: String, index: int) -> float:
	var pose: Array = POSE_DATA.data.get(mood, POSE_DATA.data["neutral"])
	return float(pose[index]) * _intensity if index < pose.size() else 0.0


## Scenery opts in by group. A directed target always has priority.
func _interest() -> Node3D:
	if _attention != null:
		var explicit := _attention.get_ref() as Node3D
		if is_instance_valid(explicit) and explicit.is_inside_tree():
			return explicit
	if _bones.size() != BONE_COUNT or _active_emotion not in ["neutral","curious","happy","excited"]:
		return null
	if _clock >= _scan_after:
		_scan_after = _clock + 0.2
		_nearby = null
		var nearest := 2.5 * 2.5
		var head_world := _skeleton.global_transform * _skeleton.get_bone_global_pose(_head)
		for node in _skeleton.get_tree().get_nodes_in_group(&"chibi_interest"):
			var candidate := node as Node3D
			if candidate == null or not candidate.is_visible_in_tree() or candidate.get_world_3d() != _skeleton.get_world_3d():
				continue
			var offset := candidate.global_position - head_world.origin
			if offset.length_squared() < nearest and offset.dot(head_world.basis.z) > 0.0:
				nearest = offset.length_squared()
				_nearby = weakref(candidate)
	if _nearby != null:
		var nearby := _nearby.get_ref() as Node3D
		if is_instance_valid(nearby) and nearby.is_visible_in_tree():
			return nearby
	return null


func _update_attention(delta: float) -> void:
	var target_angle := Vector2.ZERO
	if is_instance_valid(_skeleton) and _head >= 0 and _skeleton.is_inside_tree():
		var target := _interest()
		if is_instance_valid(target):
			var head_world := _skeleton.global_transform * _skeleton.get_bone_global_pose(_head)
			var direction := head_world.basis.inverse() * (target.global_position - head_world.origin)
			if direction.length_squared() > 0.0001:
				direction = direction.normalized()
				target_angle = Vector2(direction.z * deg_to_rad(8.0), -direction.x * deg_to_rad(12.0)) * _intensity
	_attention_angle = _attention_angle.lerp(target_angle, 1.0 - exp(-8.0 * delta))


## Called once during the skeleton modifier, after the body and head poses.
func apply_pose(skeleton: Skeleton3D, movement_pitch: float, movement_roll: float) -> void:
	if _bones.is_empty() or skeleton == null:
		return
	if _bones.size() != BONE_COUNT:
		var head_rotation := skeleton.get_bone_global_pose(_head).basis.orthonormalized().get_rotation_quaternion() if _head >= 0 else Quaternion.IDENTITY
		var attention := head_rotation * Quaternion.from_euler(Vector3(_attention_angle.x, 0.0, _attention_angle.y)) * head_rotation.inverse()
		var movement := Quaternion.from_euler(Vector3(movement_pitch + _legacy_angle.x, 0.0, movement_roll + _legacy_angle.y))
		_rotate_in_skeleton_axes(skeleton, _bones[0], attention * movement)
		return
	var parent_index := skeleton.get_bone_parent(_bones[0])
	var parent_pose := skeleton.get_bone_global_pose(parent_index) if parent_index >= 0 else Transform3D.IDENTITY
	var head_pose := skeleton.get_bone_global_pose(_head) if _head >= 0 else Transform3D.IDENTITY
	var local_poses: Array[Transform3D] = []
	for bone in _bones:
		local_poses.append(skeleton.get_bone_pose(bone))
	var movement := Vector2(movement_pitch, movement_roll)
	_collision_weight = _allowed_strength(parent_pose, head_pose, local_poses, movement)
	var head_rotation := head_pose.basis.orthonormalized().get_rotation_quaternion()
	var previous := 0.0
	for i in BONE_COUNT:
		var cumulative := deg_to_rad(_rolls[i]) * _collision_weight
		var offset := head_rotation * Quaternion(Vector3(0.0, 0.0, 1.0), cumulative - previous) * head_rotation.inverse()
		if i == 0:
			var attention := head_rotation * Quaternion.from_euler(Vector3(_attention_angle.x * _collision_weight, 0.0, _attention_angle.y * _collision_weight)) * head_rotation.inverse()
			offset *= attention * Quaternion.from_euler(Vector3(movement.x * _collision_weight, 0.0, movement.y * _collision_weight))
		_rotate_in_skeleton_axes(skeleton, _bones[i], offset)
		previous = cumulative


func _rotate_in_skeleton_axes(skeleton: Skeleton3D, bone: int, offset: Quaternion) -> void:
	var parent := skeleton.get_bone_parent(bone)
	var parent_rotation := skeleton.get_bone_global_pose(parent).basis.orthonormalized().get_rotation_quaternion() if parent >= 0 else Quaternion.IDENTITY
	var local_offset := parent_rotation.inverse() * offset * parent_rotation
	skeleton.set_bone_pose_rotation(bone, (local_offset * skeleton.get_bone_pose_rotation(bone)).normalized())


func _allowed_strength(parent_pose: Transform3D, head_pose: Transform3D, poses: Array[Transform3D], movement: Vector2) -> float:
	# Protect the visible chain against conservative head-mounted ellipsoids.
	# The first two joints are intentionally embedded in the crown. Where even
	# the rest chain touches a proxy, do not make that existing overlap deeper.
	var baseline := _clearances(parent_pose, head_pose, poses, movement, 0.0)
	var desired := _clearances(parent_pose, head_pose, poses, movement, 1.0)
	if _clearances_safe(desired, baseline):
		return 1.0
	var low := 0.0
	var high := 1.0
	for _iteration in 10:
		var middle := (low + high) * 0.5
		var candidate := _clearances(parent_pose, head_pose, poses, movement, middle)
		if _clearances_safe(candidate, baseline):
			low = middle
		else:
			high = middle
	return low


func _clearances_safe(candidate: Array[Vector3], baseline: Array[Vector3]) -> bool:
	for i in candidate.size():
		var c := candidate[i]
		var b := baseline[i]
		if c.x + 0.0001 < minf(1.0, b.x) or c.y + 0.0001 < minf(1.0, b.y) or c.z + 0.0001 < minf(1.0, b.z):
			return false
	return true


func _clearances(parent_pose: Transform3D, head_pose: Transform3D, poses: Array[Transform3D], movement: Vector2, strength: float) -> Array[Vector3]:
	var samples: Array[Vector3] = []
	var parent := parent_pose
	var head_rotation := head_pose.basis.orthonormalized().get_rotation_quaternion()
	var to_bind := _head_rest * head_pose.affine_inverse()
	var previous_angle := 0.0
	var previous_point := Vector3.ZERO
	for i in BONE_COUNT:
		var current: Transform3D = parent * poses[i]
		var angle := deg_to_rad(_rolls[i]) * strength
		var offset := head_rotation * Quaternion(Vector3(0.0, 0.0, 1.0), angle - previous_angle) * head_rotation.inverse()
		if i == 0:
			var attention := head_rotation * Quaternion.from_euler(Vector3(_attention_angle.x * strength, 0.0, _attention_angle.y * strength)) * head_rotation.inverse()
			offset *= attention * Quaternion.from_euler(Vector3(movement.x * strength, 0.0, movement.y * strength))
		current.basis = Basis(offset) * current.basis
		var point := to_bind * current.origin
		if i >= 2:
			samples.append(_sample_clearance((previous_point + point) * 0.5))
			samples.append(_sample_clearance(point))
		previous_point = point
		previous_angle = angle
		parent = current
	var tip := to_bind * (parent * _tip_local)
	samples.append(_sample_clearance((previous_point + tip) * 0.5))
	samples.append(_sample_clearance(tip))
	return samples


func _sample_clearance(point: Vector3) -> Vector3:
	return Vector3(
		((point - CROWN_CENTER) / CROWN_RADII).length(),
		((point - GOGGLE_LEFT) / GOGGLE_RADII).length(),
		((point - GOGGLE_RIGHT) / GOGGLE_RADII).length())
