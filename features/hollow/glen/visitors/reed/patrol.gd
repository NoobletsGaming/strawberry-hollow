extends RefCounted
## A single quiet outing from the woven rail. Frames and targets are in the
## boat's local space, with +Z forward and +Y up. No nodes or state are owned.

const OUT := 0.66

static func _valid_frame(frame: Transform3D) -> bool:
	return (frame.origin.is_finite() and frame.basis.x.is_finite() and frame.basis.y.is_finite()
		and frame.basis.z.is_finite() and frame.basis.determinant() > 0.000001)

static func _valid_flower(flower: Vector3, perch: Vector3) -> bool:
	# Only a real tip on this small boat may draw the guide away from the rail.
	return (flower.is_finite() and absf(flower.x) <= 0.45 and absf(flower.z) <= 0.85
		and flower.y >= perch.y - 0.04 and flower.y <= perch.y + 1.0)

static func _excursion(phase: float) -> float:
	return smoothstep(0.09, 0.37, phase) * (1.0 - smoothstep(0.81, 1.0, phase))

static func _hover(phase: float) -> float:
	return smoothstep(0.33, 0.42, phase) * (1.0 - smoothstep(0.79, 0.88, phase))

static func _position(perch: Vector3, inspect: Vector3, water: Vector3, phase: float, weight: float) -> Vector3:
	var e := _excursion(phase) * weight
	var turn := smoothstep(0.55, 0.77, phase)
	var goal := inspect.lerp(water, turn)
	# Move out across the rail before travelling along the pots. The reverse
	# follows the same corridor, even when a modal fades the outing mid-flight.
	var p := Vector3(
		lerpf(perch.x, goal.x, smoothstep(0.0, 0.30, e)),
		lerpf(perch.y, goal.y, smoothstep(0.0, 0.85, e)) + sin(PI * e) * 0.18,
		lerpf(perch.z, goal.z, smoothstep(0.38, 1.0, e)))
	var hover := _hover(phase) * weight
	p += Vector3(0.007 * sin(phase * 37.0 + 0.4), 0.010 * sin(phase * 29.0 + 0.8),
		0.008 * sin(phase * 23.0 + 0.2)) * hover
	return p

static func _travel(phase: float) -> float:
	var amount := 0.0
	for span: Vector2 in [Vector2(0.09, 0.37), Vector2(0.55, 0.77), Vector2(0.81, 1.0)]:
		var t := clampf((phase - span.x) / (span.y - span.x), 0.0, 1.0)
		amount = maxf(amount, pow(sin(PI * t), 2.0))
	return amount

## phase is one outing from 0 to 1. trust and weight are visual weights, not
## saved values. Pass INF for a missing flower or friend. The returned frame
## is boat-local, look is guide-local and mode/amount feed river_guide.act().
static func sample(perch: Transform3D, flower: Vector3, friend: Vector3, phase: float,
		trust: float, weight: float = 1.0) -> Dictionary:
	if not _valid_frame(perch):
		return {"frame": Transform3D.IDENTITY, "look": Vector3.INF, "mode": "rest", "amount": 0.0}
	var p := clampf(phase, 0.0, 1.0) if is_finite(phase) else 0.0
	var confidence := clampf(trust, 0.0, 1.0) if is_finite(trust) else 0.0
	var w := clampf(weight, 0.0, 1.0) if is_finite(weight) else 0.0
	w *= smoothstep(0.02, 0.45, confidence)
	var side := 1.0 if perch.origin.x >= 0.0 else -1.0
	var outer := absf(perch.origin.x) + OUT
	var has_flower := _valid_flower(flower, perch.origin)
	var water := Vector3(side * outer, perch.origin.y + 0.055, perch.origin.z - 0.15)
	var inspect := water
	if has_flower:
		var near_x := maxf(absf(perch.origin.x) + 0.40, side * flower.x + 0.50)
		inspect = Vector3(side * near_x, maxf(perch.origin.y + 0.07, flower.y + 0.035), flower.z)
	var pos := _position(perch.origin, inspect, water, p, w)
	var target := flower if has_flower else water + Vector3.DOWN * 0.10
	if friend.is_finite():
		var attention := smoothstep(0.55, 0.77, p) * smoothstep(0.30, 0.65, confidence)
		target = target.lerp(friend, attention)
	var air := smoothstep(0.0, 0.16, _excursion(p) * w)
	if air <= 0.00001:
		var rest_look := perch.affine_inverse() * target if w > 0.0 else Vector3.INF
		return {"frame": perch, "look": rest_look, "mode": "rest", "amount": 0.0}
	var before := _position(perch.origin, inspect, water, maxf(0.0, p - 0.008), w)
	var after := _position(perch.origin, inspect, water, minf(1.0, p + 0.008), w)
	var motion := after - before
	var gaze := target - pos
	var yaw := atan2(gaze.x, gaze.z)
	var pitch := -clampf(atan2(gaze.y, Vector2(gaze.x, gaze.z).length()), -0.22, 0.22)
	var travel := _travel(p)
	if Vector2(motion.x, motion.z).length_squared() > 0.00000001:
		yaw = lerp_angle(yaw, atan2(motion.x, motion.z), travel * 0.66)
		pitch = lerpf(pitch, -clampf(atan2(motion.y, Vector2(motion.x, motion.z).length()), -0.22, 0.22), travel * 0.65)
	var left := (pos - before).normalized()
	var right := (after - pos).normalized()
	var bank := clampf(-left.cross(right).y * 1.8, -0.23, 0.23) * travel
	bank += 0.025 * sin(p * 19.0) * _hover(p)
	var flying := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, bank)
	var rotation := perch.basis.orthonormalized().slerp(flying, air)
	var frame := Transform3D(rotation, pos)
	return {"frame": frame, "look": frame.affine_inverse() * target, "mode": "fly", "amount": air}
