extends RefCounted
## On the pitch the ball can line up exactly behind Chibi's head and feet.
## Ease the spring arm around her shoulder without steering the character or
## changing the look direction used by the stick, the compass or the next scene.

const PITCH := preload("res://levels/act_i/sunlit_hollow/pitch.gd")
const SHOULDER := 0.51
const BOOT_YAW := 0.24
const CLEARANCE := 0.40
const LIMIT := 4.95

var offset := Vector2.ZERO
var _side := 0.0
var _last_look := Vector2.INF
var _previous_feet := Vector3.INF
var _manual := false
var _applied := Basis.IDENTITY

func reset() -> void:
	offset = Vector2.ZERO
	_side = 0.0
	_last_look = Vector2.INF
	_previous_feet = Vector3.INF
	_manual = false

func release(player: ChibiPlayer) -> void:
	# Scripted sequences may already own the lens. Only return a view that
	# is still ours, and never touch a separate cinematic camera.
	if offset != Vector2.ZERO and player.camera.current and player.camera_arm.global_basis.is_equal_approx(_applied):
		player.camera_arm.global_rotation = Vector3(player._display_pitch, player._display_yaw, 0.0)
	reset()

func frame(player: ChibiPlayer, field: Node, delta: float) -> void:
	if not player._controls_enabled or not player.camera.current:
		release(player)
		return
	var feet: Vector3 = field.opening.player_position()
	var aim := Vector2(player._camera_yaw, player._camera_pitch)
	var shift := advance(delta, feet, aim, field.ball_motion.position,
			field.kickabout.spare.position, field._ball_kick_time)
	if shift != Vector2.ZERO:
		player.camera_arm.global_rotation = Vector3(
				player._display_pitch + shift.y, player._display_yaw + shift.x, 0.0)
		_applied = player.camera_arm.global_basis

func advance(delta: float, feet: Vector3, look: Vector2, first: Vector3,
		other: Vector3, kick_age: float) -> Vector2:
	# The player restores their chosen view every frame. Never inherit a
	# shoulder from a different place after a replay or a position restore.
	if not _previous_feet.is_finite() or feet.distance_squared_to(_previous_feet) > 3.24:
		reset()
	elif absf(angle_difference(_last_look.x, look.x)) > .0001 or absf(_last_look.y - look.y) > .0001:
		_manual = true
	_previous_feet = feet
	_last_look = look
	var base := Vector3(feet.x, 0., feet.z)
	var a := _offset_to_ball(base, first)
	var b := _offset_to_ball(base, other)
	var ball := a if a.length_squared() < b.length_squared() else b
	var distance := ball.length()
	var following := kick_age >= 0. and kick_age < .52 and _side != 0.0
	if distance >= LIMIT and not following:
		_manual = false
	var wanted := Vector2.ZERO
	if not _manual and feet.y < .95 and look.y < .24 and look.y > -.78:
		if following:
			wanted = offset
		elif distance < LIMIT:
			var angle := angle_difference(look.x, atan2(-ball.x, -ball.z))
			if absf(angle) < CLEARANCE and distance > .025:
				# Pick a shoulder once. Look past the leading boot on a
				# straight approach along the touchline.
				if _side == 0.0:
					_side = -signf(angle) if absf(angle) > .045 else -signf(sin(look.x))
					if _side == 0.0:
						_side = -1.0
				var weight := smoothstep(0., LIMIT - 2.25, LIMIT - distance)
				weight *= 1.0 - smoothstep(.13, CLEARANCE, absf(angle))
				weight *= smoothstep(-.78, -.43, look.y)
				# In the last two steps the swinging boot can hide the ball.
				# Ease around the same shoulder, keeping the horizon and
				# the player's stick direction unchanged.
				var close := 1.0 - smoothstep(1.15, 3.6, distance)
				var shoulder := _side * (SHOULDER + BOOT_YAW * close)
				wanted = Vector2(shoulder, clampf(-.47 - look.y, -.25, 0.0)) * weight
	var speed := 3.5 if _manual else 2.0
	# Limit angular travel even on the frame a foot makes contact.
	var dt := clampf(delta, 0.0, .065)
	var target := offset.lerp(wanted, 1.0 - exp(-9.0 * dt))
	offset = offset.move_toward(target, speed * dt)
	if wanted == Vector2.ZERO and offset.length_squared() < .000001:
		offset = Vector2.ZERO
		_side = 0.0
	return offset

static func _offset_to_ball(base: Vector3, ball: Vector3) -> Vector3:
	if (base.z - 3.) * (ball.z - 3.) < 0. and absf(base.x - PITCH.ENTRANCE_X) > PITCH.ENTRANCE_HALF_WIDTH - .15:
		return Vector3.INF
	return Vector3(ball.x - base.x, 0., ball.z - base.z)
