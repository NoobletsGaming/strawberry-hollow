extends RefCounted
## Deterministic rolling football for both the driveway and the pitch.
## Coordinates are horizontal survey metres. The owner supplies the ground.

const RADIUS := 0.14
# The samples are points inside the shoe. Include the rounded leather cap.
const TOE_MARGIN := 0.046
var position := Vector3.ZERO
var velocity := Vector3.ZERO
var orientation := Basis.IDENTITY
var kick_count := 0
var _cooldown := 0.0
var swing_angle := 0.0
var swing_side := "r"
var _follow := -1.0
var _impact_swing := 0.0
var _actor: Node3D
var _rig: Skeleton3D
var _sockets: Array[Dictionary] = []
var _sampled: Array[Vector3] = []
var _sample_origin := Vector3.ZERO
var _previous: Array[Vector3] = []

func reset(at: Vector3) -> void:
	position = Vector3(at.x, 0, at.z)
	velocity = Vector3.ZERO
	orientation = Basis.IDENTITY
	kick_count = 0
	_cooldown = 0
	swing_angle = 0.0
	swing_side = "r"
	_follow = -1.0
	_impact_swing = 0.0
	_previous.clear()
	_sampled.clear()

## Bind the travel shoes to the same bones used by the visible character.
func bind_feet(actor: Node3D, rig: Skeleton3D) -> void:
	_actor = actor
	_rig = rig
	_sockets.clear()
	if not is_instance_valid(actor) or not is_instance_valid(rig):
		return
	for node in actor.find_children("TravelShoe*", "MeshInstance3D", true, false):
		var shoe := node as MeshInstance3D
		var socket := shoe.get_parent() as BoneAttachment3D
		if not socket:
			continue
		var bone := rig.find_bone(socket.bone_name)
		if bone < 0:
			continue
		_sockets.append({"bone": bone, "side": "l" if str(shoe.name).ends_with("_l") else "r",
			"tip": shoe.transform * Vector3(0.0, -0.20, 0.48)})

## Called by the pose modifier after the kick and gait have been applied.
func sample_feet(rig: Skeleton3D) -> void:
	if not is_instance_valid(_actor) or rig != _rig:
		return
	_sample_origin = _actor.global_position
	_sampled.clear()
	for socket in _sockets:
		var pose := rig.global_transform * rig.get_bone_global_pose(socket.bone)
		_sampled.append(pose * (socket.tip as Vector3))

## Sweep the toe through the ball so a fast step cannot pass through it.
func toe_touches(a: Vector3, b: Vector3, centre: Vector3) -> bool:
	var line := b - a
	var t := clampf((centre - a).dot(line) / line.length_squared(), 0.0, 1.0) if line.length_squared() > 0.000001 else 0.0
	return (a + line * t).distance_to(centre) <= RADIUS + TOE_MARGIN

## The pitch rail has a clear entrance. A ball can roll out through it and
## back in from the path while the timber stops it elsewhere.
func resolve_front_rail(previous: Vector3, centre_x: float, rail_z: float, half_width: float) -> void:
	if absf(position.x - centre_x) < half_width - RADIUS - 0.125:
		return
	var margin := RADIUS + 0.075
	if previous.z <= rail_z and position.z > rail_z - margin and velocity.z > 0.0:
		position.z = rail_z - margin
		velocity.z *= -0.64
	elif previous.z >= rail_z and position.z < rail_z + margin and velocity.z < 0.0:
		position.z = rail_z + margin
		velocity.z *= -0.64

func kick(direction: Vector3, speed: float) -> void:
	var flat := Vector3(direction.x, 0, direction.z)
	if flat.length_squared() < 0.001:
		return
	velocity = flat.normalized() * clampf(speed, 0, 7)
	_cooldown = 0.34
	kick_count += 1

func strike(aim: Vector3, power: float, side: String) -> void:
	kick(aim, power)
	swing_side = side
	_impact_swing = minf(swing_angle, -0.40)
	_follow = 0.0

func can_strike() -> bool:
	return _cooldown <= 0.0 and velocity.length_squared() < 0.35 * 0.35

func advance(delta: float, feet: Vector3, movement: Vector3, bounds: Rect2, centre_y: float = NAN) -> void:
	_cooldown = maxf(0, _cooldown - delta)
	var offset := position - Vector3(feet.x, 0, feet.z)
	var speed := Vector3(movement.x, 0, movement.z).length()
	var heading := Vector3(movement.x, 0, movement.z).normalized() if speed > 0.001 else Vector3.ZERO
	var centre := Vector3(position.x, centre_y if is_finite(centre_y) else feet.y + RADIUS, position.z)
	var tips: Array[Vector3] = []
	if not _sampled.is_empty():
		for tip in _sampled:
			tips.append(tip + feet - _sample_origin)
	elif speed > 0.22:
		# Headless play has no rendered skeleton update. Use the same toe reach.
		var right := heading.cross(Vector3.UP).normalized()
		for side in [-1.0, 1.0]:
			# Without pose samples the caller provides the start of the step.
			# Sweep through its end, including the first coarse simulation tick.
			var origin: Vector3 = feet + heading * .255 + right * side * .09 + Vector3.UP * .035
			if _previous.size() <= tips.size():
				_previous.append(origin)
			tips.append(origin + heading * minf(speed * delta, .34))
	var near := INF
	var nearest := -1
	var contact := false
	for i in tips.size():
		var tip: Vector3 = tips[i]
		var distance := tip.distance_to(centre)
		if distance < near:
			near = distance
			nearest = i
		var prior: Vector3 = _previous[i] if i < _previous.size() else tip
		# Never sweep from a previous spawn or a distant save position.
		if prior.distance_squared_to(tip) > 0.64:
			prior = tip
		if speed > 0.22 and offset.dot(heading) > -0.04 and toe_touches(prior, tip, centre):
			contact = true
			nearest = i
			break
	var side := "r" if nearest < 0 or nearest >= _sockets.size() else str(_sockets[nearest].side)
	if contact and _cooldown <= 0.0:
		var normal := centre - tips[nearest]
		normal.y = 0.0
		var aim := (heading + normal.normalized() * 0.25).normalized() if normal.length_squared() > 0.001 else heading
		# A moving toe transfers enough speed for the ball to leave the shoe
		# promptly, even when Chibi continues walking through the kick.
		strike(aim, 1.8 + speed * 1.22, side)
	if _follow >= 0.0:
		_follow += delta
		var follow_angle := lerpf(_impact_swing, -0.68, smoothstep(0.0, 0.065, _follow))
		follow_angle *= 1.0 - smoothstep(0.065, 0.38, _follow)
		swing_angle = follow_angle
		if _follow >= 0.38:
			_follow = -1.0
	else:
		var prepare := (1.0 - smoothstep(0.14, 0.44, near)) if speed > 0.6 and offset.dot(heading) > 0.0 else 0.0
		var target := 0.14 * sin(prepare * PI) - 0.62 * smoothstep(0.26, 0.9, prepare)
		if prepare > 0.0:
			swing_side = side
		swing_angle = move_toward(swing_angle, target, delta * 8.5)
	_previous = tips
	var previous := position
	position += velocity * delta
	var lo := bounds.position + Vector2.ONE * RADIUS
	var hi := bounds.end - Vector2.ONE * RADIUS
	if position.x < lo.x or position.x > hi.x:
		position.x = clampf(position.x, lo.x, hi.x)
		velocity.x *= -0.64
	if position.z < lo.y or position.z > hi.y:
		position.z = clampf(position.z, lo.y, hi.y)
		velocity.z *= -0.64
	var travel := position - previous
	if travel.length_squared() > 0.0000001:
		var axis := Vector3.UP.cross(travel).normalized()
		orientation = Basis(axis, travel.length() / RADIUS) * orientation
		orientation = orientation.orthonormalized()
	velocity *= exp(-1.22 * delta)
	if velocity.length_squared() < 0.012:
		velocity = Vector3.ZERO
