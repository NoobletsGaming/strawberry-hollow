extends "res://tests/sandboxed_test.gd"
## Exercise the actual hoverfly and path in isolation. Positions are in the
## host's local world units, including the live flower tip's small movement.
const FLY := preload("res://features/hollow/immersion/orchard/hoverfly.gd")
const TRIP := preload("res://features/hollow/immersion/orchard/approach.gd")
const LEGS := preload("res://features/hollow/immersion/orchard/tarsi.gd")
const CROWN := Vector3(108.8, 8.54, -40.5)
const HZ := 120.0
var checks := 0
var faults := 0


func _initialize() -> void:
	call_deferred("_run")


func _expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		faults += 1
		if faults < 8:
			push_error(label)


func _tip(t: float) -> Vector3:
	return CROWN + Vector3(0.008*sin(1.8*t), 0.004*sin(1.35*t), 0.007*cos(1.7*t))


func _reflect(p: Vector3) -> Vector3:
	return Vector3(-p.x, p.y, p.z)


func _check_joins(land: bool) -> void:
	var trip := TRIP.new()
	trip.begin(CROWN if land else Vector3.INF, CROWN, true, 0.4)
	var joins := PackedFloat64Array([1.74, 2.16, 2.67, 2.89, TRIP.REST, TRIP.LIFT, 7.42, 7.84, TRIP.HOME] if land else [1.74, 2.13, 2.98, 4.38, TRIP.PASS])
	for t in joins:
		var before := trip._path(t - 0.0001)
		var after := trip._path(t + 0.0001)
		_expect(before.is_finite() and after.is_finite() and before.distance_to(after) < 0.0015,
			"Continuous path at join %.3f (land %s)" % [t, land])


func _check_follow() -> void:
	var trip := TRIP.new()
	trip.begin(CROWN, CROWN, true, 0.0)
	_expect(trip.near(CROWN + Vector3.RIGHT*0.094)
		and not trip.near(CROWN + Vector3.RIGHT*0.096)
		and not trip.near(Vector3.INF), "Only the nearby finite sprig can be followed")
	var absent: Array[Vector3] = [CROWN + Vector3.RIGHT*2.0]
	var moving: Array[Vector3] = [CROWN + Vector3.RIGHT*2.0, _tip(1.0)]
	_expect(not trip.follow(absent) and trip.target == CROWN, "Closed sprig does not switch banks")
	_expect(trip.follow(moving) and trip.target == moving[1] and trip.over == moving[1],
		"Follow the same living tip even if another is listed first")
	trip.begin(Vector3.INF, CROWN, false, 0.0)
	var empty: Array[Vector3] = []
	_expect(trip.follow(empty) and not trip.can_land and trip.over == CROWN,
		"A passing flight needs no open flower")


func _planted(fly: FLY, tip: Vector3) -> bool:
	for side: float in [-1.0, 1.0]:
		for leg in 3:
			for hand: float in [-1.0, 1.0]:
				var toe: Vector3 = LEGS._claw_path(side, leg, 2, hand)[-1]
				var p := fly.transform * toe
				if absf(p.y - tip.y) > 0.00008 or p.distance_to(tip) > 0.075:
					return false
	return true


func _exercise(a: FLY, b: FLY, land: bool, phase: float) -> void:
	var left := TRIP.new()
	var right := TRIP.new()
	var target := CROWN if land else Vector3.INF
	left.begin(target, CROWN, true, phase)
	right.begin(target, CROWN, false, phase)
	var duration: float = left.length()
	var previous := Transform3D.IDENTITY
	var previous_t := 0.0
	var max_speed := 0.0
	var max_turn := 0.0
	var max_mirror := 0.0
	var max_basis := 0.0
	var closest_pass := INF
	var sip_samples := Vector2i.ZERO
	var contacts := true
	var planted := true
	var finite := true
	var followed := true
	var axes: Array[Vector3] = [Vector3.RIGHT, Vector3.UP, Vector3.BACK]
	for i in ceili(duration*HZ) + 1:
		var t := minf(float(i)/HZ, duration)
		var tip := _tip(t)
		var open: Array[Vector3] = [CROWN + Vector3.RIGHT*2.0, tip]
		followed = followed and left.follow(open) and right.follow(open)
		left.apply(a, t)
		right.apply(b, t)
		var frame := a.transform
		finite = (finite and frame.origin.is_finite() and frame.basis.x.is_finite()
			and frame.basis.y.is_finite() and frame.basis.z.is_finite()
			and b.transform.origin.is_finite())
		if i > 0:
			var dt := t - previous_t
			max_speed = maxf(max_speed, frame.origin.distance_to(previous.origin)/dt)
			var q := frame.basis.orthonormalized().get_rotation_quaternion()
			var last_q := previous.basis.orthonormalized().get_rotation_quaternion()
			max_turn = maxf(max_turn, q.angle_to(last_q)/dt)
		# A pass with both flowers closed is centred on the bank. Only
		# a landing is anchored to the live, moving flower.
		var anchor := tip if land else CROWN
		max_mirror = maxf(max_mirror, _reflect(frame.origin - anchor).distance_to(b.transform.origin - anchor))
		for axis in axes:
			max_basis = maxf(max_basis, (frame.basis * axis).distance_to(_reflect(b.transform.basis * _reflect(axis))))
		if land:
			var which := -1
			if t >= 4.70 and t <= 4.88:
				which = 0
			elif t >= 5.97 and t <= 6.09:
				which = 1
			if which >= 0:
				sip_samples[which] += 1
				contacts = (contacts and left.sip > 0.999 and left.air < 0.00001
					and (a.transform * a.mouth()).distance_to(tip) < 0.0005
					and (b.transform * b.mouth()).distance_to(tip) < 0.0005)
				planted = planted and _planted(a, tip) and _planted(b, tip)
		else:
			closest_pass = minf(closest_pass, (a.transform * a.mouth()).distance_to(CROWN))
			finite = finite and is_equal_approx(left.air, 1.0) and is_zero_approx(left.sip)
		previous = frame
		previous_t = t
	_expect(finite and followed, "Finite transforms and valid follow throughout the flight")
	_expect(max_speed < 6.4, "Travel stays below 6.4 world units/s, including gentle tip motion")
	_expect(max_turn < 12.0, "Heading changes smoothly rather than snapping")
	# The shared lateral flutter is not reflected, so the two paths can differ
	# by twice its 0.018 amplitude. The body orientation is exactly mirrored.
	_expect(max_mirror <= 0.0361 and max_basis < 0.00002, "Mirrored poses retain only the shared flutter")
	if land:
		_expect(sip_samples.x >= 10 and sip_samples.y >= 10 and contacts,
			"Both full sips place the mouth on the moving flower")
		_expect(planted, "All six toes remain on the flower plane through both sips")
	else:
		_expect(closest_pass > 0.20 and frame_distance_from_crown(a) > 4.0,
			"A fly-through clears the flower and departs without drinking")
	print("APPROACH land=", land, " speed=", max_speed, " turn=", max_turn,
		" mirror=", max_mirror, " basis=", max_basis)


func frame_distance_from_crown(fly: FLY) -> float:
	return fly.position.distance_to(CROWN)


# The player can step right up to the north-east inside corner. Sweep the
# whole entrance, closed pass, drink and exit under both headings. The last
# test mark used to be less than two centimetres from a passing insect.
func _clear_bank(fly: FLY, land: bool, east: bool) -> void:
	var centre := Vector3(109.83,8.54,-40.5) if east else Vector3(107.72,8.54,-40.5)
	var crown := Vector3(109.863,8.478,-40.51) if east else Vector3(107.71,8.46,-40.43)
	var closest := INF
	var speed := .0
	var worst := .0
	var sample := 0
	var marks := [Vector2(105.46,-39.75),Vector2(108.,-41.73),Vector2(110.54,-39.75),
			Vector2(110.54,-40.60),Vector2(110.22,-40.60)]
	var trip := TRIP.new()
	for phase: float in [.4,4.81,11.44]:
		for mirror: bool in [false,true]:
			trip.begin(crown if land else Vector3.INF,centre,mirror,phase)
			var previous := Vector3.INF
			for frame in floori(trip.length()*60.)+1:
				var t := frame/60.
				if land:
					var tip := crown+(_tip(t)-CROWN)
					var moving: Array[Vector3] = [tip]
					trip.follow(moving)
				trip.apply(fly,t)
				var p := fly.position
				if previous.is_finite():
					speed = maxf(speed,p.distance_to(previous)*60.)
				previous = p
				if p.y>9.85:
					continue
				sample += 1
				var pos := Vector2(p.x,p.z)
				for mark: Vector2 in marks:
					closest = minf(closest,pos.distance_to(mark))
				# Signed outward distance from the angled eastern walk edge.
				# The western sprig lies inside the water line.
				if east:
					worst = maxf(worst, (pos-Vector2(110.05,-40.12)).dot(Vector2(.63,-.31).normalized()))
	print("HOVERFLY RIM east=",east," land=",land," nearest=",closest,
			" overhead=",worst," speed=",speed," samples=",sample)
	_expect(sample>1000 and closest>.31, "Stay clear of a child watching from either side")
	_expect(worst<.07, "Keep the passing body off the walking bank at head height")
	_expect(speed<6.4, "Neither bank makes the visitor dart faster than normal")


func _run() -> void:
	_check_follow()
	_check_joins(true)
	_check_joins(false)
	var a := FLY.new()
	var b := FLY.new()
	root.add_child(a)
	root.add_child(b)
	a.setup()
	b.setup()
	for phase: float in [0.4, 2.0]:
		_exercise(a, b, true, phase)
		_exercise(a, b, false, phase)
	for bank: bool in [false,true]:
		_clear_bank(a,false,bank)
		_clear_bank(a,true,bank)
	a.free()
	b.free()
	print("HOVERFLY APPROACH ", checks, " checks, ", faults, " failures")
	quit(1 if faults else 0)
