extends RefCounted

static func distance_at(seconds: float, length: float) -> float:
	# Continuous speed through the lake, gates and final stop.
	var t := clampf(seconds, 0.0, 50.0)
	var f: float
	if t < 25.0:
		f = _hermite(t / 25.0, 0.0, 0.36, 0.0144 * 25.0, 0.018 * 25.0)
	elif t < 38.0:
		f = _hermite((t - 25.0) / 13.0, 0.36, 0.72, 0.018 * 13.0, 0.034 * 13.0)
	else:
		f = _hermite((t - 38.0) / 12.0, 0.72, 1.0, 0.034 * 12.0, 0.0)
	return length * f

static func _hermite(t: float, a: float, b: float, va: float, vb: float) -> float:
	var t2 := t * t
	var t3 := t2 * t
	return (2.0 * t3 - 3.0 * t2 + 1.0) * a + (t3 - 2.0 * t2 + t) * va \
		+ (-2.0 * t3 + 3.0 * t2) * b + (t3 - t2) * vb

static func frame_at(curve: Curve3D, distance: float) -> Transform3D:
	var length := curve.get_baked_length()
	var d := clampf(distance, 0.0, length)
	var p := curve.sample_baked(d, true)
	var a := curve.sample_baked(maxf(0.0, d - 0.3), true)
	var b := curve.sample_baked(minf(length, d + 0.3), true)
	return Transform3D(Basis.looking_at((b - a).normalized(), Vector3.UP), p)
