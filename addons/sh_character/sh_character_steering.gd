extends RefCounted


static func planar_velocity(
	current: Vector3, target: Vector3, acceleration: float, traction: float, delta: float
) -> Vector3:
	if traction > 0.0 and not target.is_zero_approx():
		# Keep the straight-line rate from rest while redirecting existing momentum.
		var redirected := target.normalized() * current.length()
		current = current.lerp(redirected, minf(traction * delta, 1.0))
	return current.move_toward(target, maxf(0.0, acceleration) * delta)


static func yaw_step(
	current: float, target: float, turn_speed: float, delta: float, last_turn_sign: float
) -> float:
	var remaining := angle_difference(current, target)
	if absf(remaining) >= PI - 0.001:
		# At a half-turn either side is valid. Prefer the most recent turn side.
		remaining = last_turn_sign * absf(remaining)
	var max_step := maxf(0.0, turn_speed) * delta
	return clampf(remaining, -max_step, max_step)
