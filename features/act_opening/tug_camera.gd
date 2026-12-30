extends RefCounted
## A small, reversible shoulder view for the family conversation. The player
## keeps the original orbit angles and can take over at any time.

const YAW_LIMIT := 0.78
const PITCH_LIMIT := 0.18

static func screen_point(origin: Vector3, distance: float, pitch: float, yaw: float,
		aspect: float, fov: float, point: Vector3) -> Vector3:
	var basis := Basis.from_euler(Vector3(pitch, yaw, 0.0))
	var eye := origin + basis.z * distance
	var local := basis.inverse() * (point - eye)
	if local.z >= -0.05:
		return Vector3(10.0, 10.0, 0.0)
	var height := tan(deg_to_rad(fov * 0.5))
	return Vector3(local.x / (-local.z * height * aspect), -local.y / (-local.z * height), -local.z)

static func _clearance(a: Vector3, b: Vector3, aspect: float) -> float:
	return Vector2((a.x - b.x) * aspect, a.y - b.y).length()

# Screen-space circles approximate the foreground silhouettes. A landmark
# behind a nearer head or torso needs extra room even when its centre is clear.
static func obstruction(target: Vector3, blocker: Vector3, radius: float,
		aspect: float, fov: float) -> float:
	if blocker.z <= 0.05 or target.z <= blocker.z + 0.035:
		return 0.0
	var projected_radius := radius / (blocker.z * tan(deg_to_rad(fov * 0.5)))
	var gap := _clearance(target, blocker, aspect)
	return 1.0 - smoothstep(projected_radius * 0.52, projected_radius * 1.18, gap)

static func score(origin: Vector3, distance: float, pitch: float, yaw: float, aspect: float,
		fov: float, child: Vector3, eyes: Vector3, hand: Vector3, dad: Vector3) -> float:
	var c := screen_point(origin, distance, pitch, yaw, aspect, fov, child)
	var m := screen_point(origin, distance, pitch, yaw, aspect, fov, eyes)
	var h := screen_point(origin, distance, pitch, yaw, aspect, fov, hand)
	if minf(minf(c.z, m.z), h.z) <= 0.0:
		return -100.0
	var blocked := 3.4 * obstruction(m, c, 0.22, aspect, fov) \
		+ 2.6 * obstruction(h, c, 0.19, aspect, fov)
	# Dad may pass close to the lens. Allow him to leave the edge of the view
	# when that keeps Mum's face and working hand visible.
	for height: float in [0.06, 0.35, 0.60, 0.82]:
		var body := screen_point(origin, distance, pitch, yaw, aspect, fov, dad - Vector3.UP * height)
		var radius := 0.17 if height < 0.1 else 0.22
		blocked += 1.45 * obstruction(m, body, radius, aspect, fov) \
			+ 1.10 * obstruction(h, body, radius, aspect, fov)
	# Keep Chibi and the expression in frame, with room for the gesture.
	var face_clear := minf(_clearance(c, m, aspect), 0.38)
	var hand_clear := minf(_clearance(c, h, aspect), 0.38)
	var crop := maxf(0.0, absf(m.x) - 0.81) + maxf(0.0, absf(m.y) - 0.76) \
		+ maxf(0.0, absf(c.x) - 0.88) + maxf(0.0, absf(c.y) - 0.87) \
		+ maxf(0.0, absf(h.x) - 0.85) + maxf(0.0, absf(h.y) - 0.82)
	return face_clear * 1.2 + hand_clear * 1.1 - blocked - crop * 5.0

static func choose(origin: Vector3, distance: float, pitch: float, yaw: float, aspect: float,
		fov: float, child: Vector3, eyes: Vector3, hand: Vector3, dad: Vector3) -> Vector2:
	var best := -INF
	var chosen := Vector2.ZERO
	for dyaw: float in [-YAW_LIMIT, -0.52, -0.26, 0.0, 0.26, 0.52, YAW_LIMIT]:
		# Negative pitch raises the camera above the child's hair.
		for dpitch: float in [-PITCH_LIMIT, -0.09, 0.0, 0.08]:
			var value := score(origin, distance, pitch + dpitch, yaw + dyaw, aspect, fov,
				child, eyes, hand, dad)
			# Prefer the smallest adjustment when two views read equally well.
			value -= absf(dyaw) * 0.035 + absf(dpitch) * 0.04
			if value > best:
				best = value
				chosen = Vector2(dyaw, dpitch)
	return chosen
