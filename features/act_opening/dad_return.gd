extends RefCounted
## Dad only returns a ball that is actually rolling into his reachable foot.
## The strike is planned ahead of time, and the ball is launched at contact.

const BALL := preload("res://features/act_opening/ball_motion.gd")
const DRAG := 1.22
const FOLLOW := 0.36
const CONTACT_SIDE := 0.136
const CONTACT_DROP := 0.032
var time := -1.0
var contact_at := 0.0
var hit_time := -1.0
var contact_point := Vector3.ZERO
var forward := Vector3.FORWARD
var side := "r"
var source_kick := 0
var hit := false
var count := 0
var contact_error := INF

func reset() -> void:
	time = -1.0
	contact_at = 0.0
	hit_time = -1.0
	side = "r"
	hit = false
	count = 0
	contact_error = INF

func advance(delta: float, ball, centre: Vector3, player: Vector3, dad) -> void:
	var facing: Vector3 = dad.actor.global_basis.z
	facing.y = 0.0
	facing = facing.normalized()
	if time >= 0.0:
		time += delta
		if not hit and ball.kick_count != source_kick:
			time = -1.0
			return
		if not hit and time >= contact_at:
			# A changed trajectory can invalidate the planned interception.
			var expected := contact_point + forward * CONTACT_SIDE + Vector3.UP * CONTACT_DROP
			if centre.distance_to(expected) > 0.13:
				time = -1.0
				return
			contact_point = centre - forward * CONTACT_SIDE - Vector3.UP * CONTACT_DROP
			var aim := player - centre
			aim.y = 0.0
			if aim.length_squared() < 0.01 or aim.normalized().dot(forward) < 0.35:
				aim = forward
			ball.kick(aim, 3.15)
			hit = true
			hit_time = time
			count += 1
		if time >= contact_at + FOLLOW:
			time = -1.0
		return
	var velocity := Vector3(ball.velocity.x, 0.0, ball.velocity.z)
	var speed := velocity.length()
	if ball.kick_count <= 0 or speed < 0.45:
		return
	var direction := velocity / speed
	if direction.dot(facing) > -0.45:
		return
	var along := 0.0
	var sideways := INF
	var selected := "r"
	for candidate: String in ["r", "l"]:
		var anchor: Vector3 = dad.rest_toe(candidate) + facing * (CONTACT_SIDE + 0.105) + Vector3.UP * CONTACT_DROP
		var relative := anchor - centre
		relative.y = 0.0
		var run := relative.dot(direction)
		var offset := (relative - direction * run).length()
		if run > 0.0 and offset < sideways:
			along = run
			sideways = offset
			selected = candidate
	var fraction := 1.0 - DRAG * along / speed
	if along <= 0.0 or sideways > 0.18 or fraction <= 0.0:
		return
	var eta := -log(fraction) / DRAG
	if eta < 0.12 or eta > 0.58:
		return
	forward = facing
	side = selected
	contact_at = eta
	contact_point = centre + direction * along - forward * CONTACT_SIDE - Vector3.UP * CONTACT_DROP
	source_kick = ball.kick_count
	hit = false
	time = 0.0

func pose(dad) -> void:
	if time < 0.0:
		return
	var rest: Vector3 = dad.rest_toe(side)
	var toe := rest
	if time < contact_at:
		var u := clampf(time / maxf(contact_at, 0.001), 0.0, 1.0)
		var wind := rest - forward * 0.13 + Vector3.UP * 0.065
		toe = rest.lerp(wind, smoothstep(0.0, 0.49, u)).lerp(contact_point, smoothstep(0.43, 1.0, u))
	else:
		var u := clampf((time - hit_time) / FOLLOW, 0.0, 1.0)
		var reach := contact_point + forward * (0.16 * sin(PI * 0.5 * minf(u / 0.42, 1.0)))
		reach += Vector3.UP * (0.038 * sin(PI * minf(u / 0.75, 1.0)))
		toe = reach.lerp(rest, smoothstep(0.26, 1.0, u))
	dad.strike_toe(side, toe)
	if hit and absf(time - hit_time) < 0.0001:
		contact_error = dad.toe(side).distance_to(contact_point)
