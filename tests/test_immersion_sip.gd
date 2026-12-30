extends "res://tests/sandboxed_test.gd"
## The winter bow uses the actual wren rig. Check the upper bill against the
## water and both bill meshes against the rim throughout the motion.
const WREN := preload("res://features/hollow/immersion/wren/wren.gd")
const VISITOR := preload("res://features/hollow/immersion/visitor.gd")
const SIP := preload("res://features/hollow/immersion/winter/sip.gd")
const MARK := preload("res://features/hollow/immersion/rise.gd").MARK
const WATER := Vector3(0.55896, 0.754, -0.03418)
const TIP := Vector3(0.55896, 0.74654, -0.03418)
const HZ := 120.0
var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)


func _ordinary(bird: WREN, v: VISITOR) -> void:
	# The host restores this before its normal visitor pose.
	bird._body.rotation.y = 0.0
	bird.pose(v.elapsed, v.gaze.x, v.gaze.y, v.peck, v.flight,
		v.flap, v.song, v.blink, v.crouch)


func _radius(p: Vector3) -> float:
	return Vector2(p.x - MARK.x - WATER.x, p.z - MARK.z - WATER.z).length()


func _cycle(bird: WREN, v: VISITOR, phase: float) -> void:
	var pool := MARK + WATER
	var contact := MARK + TIP
	var soles := bird.soles()
	var shoulders: Array[Vector3] = [bird._wings[0].position, bird._wings[1].position]
	var previous := Vector3.ZERO
	var previous_t := 0.0
	var wet := false
	var runs := 0
	var first := INF
	var last := -INF
	var deepest := 0.0
	var fastest := 0.0
	var longest_leg := 0.0
	var highest_swallow := 0.0
	var contact_samples := 0
	var at_contact := true
	var attachments := true
	var rim_clear := true
	var depth_clear := true
	var upper_tip := true
	var idle := true
	var repeatable := true
	var bill_parts: Array[Node3D] = [bird._head.get_child(0), bird._jaw]
	var shells: Array[PackedVector3Array] = []
	for joint in bill_parts:
		var mesh := joint.get_child(0) as MeshInstance3D
		shells.append(mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX])
	for i in ceili(SIP.LENGTH*HZ) + 1:
		var t := minf(float(i)/HZ, SIP.LENGTH)
		v.elapsed = phase + t
		v.gaze = Vector2(0.70*sin(v.elapsed*0.83), 0.25*cos(v.elapsed*0.69))
		_ordinary(bird, v)
		var idle_body := bird._body.transform
		var idle_head := bird._head.transform
		var idle_tip: Vector3 = bird.transform * bird.beak()
		var tip: Vector3 = SIP.apply(bird, v, t)
		if i > 0:
			fastest = maxf(fastest, tip.distance_to(previous)/(t-previous_t))
		previous = tip
		previous_t = t
		var touching := tip.y <= pool.y
		if touching:
			if not wet:
				runs += 1
				first = minf(first, t)
			last = t
			deepest = maxf(deepest, pool.y-tip.y)
			at_contact = at_contact and _radius(tip) < 0.008
		wet = touching
		if t >= 1.60 and t <= 1.90:
			contact_samples += 1
			at_contact = at_contact and tip.distance_to(contact) < 0.00004
		if t >= 2.38 and t <= 2.44:
			highest_swallow = maxf(highest_swallow, tip.y-pool.y)
		if i == 0 or t >= SIP.LENGTH:
			idle = idle and bird._body.transform.is_equal_approx(idle_body)
			idle = idle and bird._head.transform.is_equal_approx(idle_head)
			idle = idle and tip.is_equal_approx(idle_tip)
		if i == 204:
			var second: Vector3 = SIP.apply(bird, v, t)
			repeatable = second.distance_to(tip) < 0.00001
		attachments = attachments and bird.soles() == soles
		for j in 2:
			var leg: Node3D = bird._legs[j]
			var foot: Node3D = bird._feet[j]
			var side := -1.0 if j == 0 else 1.0
			longest_leg = maxf(longest_leg, leg.position.distance_to(foot.position))
			attachments = attachments and (leg.transform * Vector3.DOWN).distance_to(foot.position) < 0.00001
			attachments = attachments and side*leg.position.x > -0.015
			attachments = attachments and bird._wings[j].position.is_equal_approx(shoulders[j])
		if t >= 0.90 and t <= 3.10:
			var head_world: Transform3D = bird.transform * bird._rig.transform * bird._body.transform * bird._head.transform
			for part in 2:
				var joint := bill_parts[part]
				var shell := joint.get_child(0) as MeshInstance3D
				var frame: Transform3D = head_world * joint.transform * shell.transform
				var nearest_tip := INF
				for p in shells[part]:
					var at := frame * p
					if part == 0:
						nearest_tip = minf(nearest_tip, at.distance_to(tip))
					var radius := _radius(at)
					if radius >= 0.135 and radius <= 0.157:
						rim_clear = rim_clear and at.y >= pool.y+0.012
					if radius < 0.135:
						depth_clear = depth_clear and pool.y-at.y <= 0.012
				if part == 0:
					upper_tip = upper_tip and nearest_tip < 0.00018
	_check(runs == 1 and first >= 1.50 and first <= 1.67 and last >= 1.90 and last <= 2.02,
		"One continuous wet contact at the intended moment")
	_check(at_contact and contact_samples >= 30 and deepest < 0.012,
		"Both the approach and full sip touch the centre at safe depth")
	_check(highest_swallow > 0.17, "The bill lifts clear of the water to swallow")
	_check(rim_clear and depth_clear and upper_tip, "The actual bill clears the rim and reaches its reported tip")
	_check(attachments and longest_leg < 0.34, "Feet stay planted, legs reconnect and wings keep their hinges")
	_check(idle and repeatable and fastest < 3.5, "The pose is smooth, repeatable and returns to ordinary idle")
	print("SIP first=", first, " last=", last, " depth=", deepest, " lift=", highest_swallow,
		" speed=", fastest, " leg=", longest_leg)


func _run() -> void:
	var bird := WREN.new()
	root.add_child(bird)
	bird.setup(1)
	bird.position = MARK + Vector3(1.04, 0.68, 0.04879)
	bird.rotation.y = 0.67
	var v := VISITOR.new()
	v.setup(bird.position, 1)
	v.phase = VISITOR.Phase.REST
	for phase: float in [0.0, 1.7, 4.5, 8.2]:
		_cycle(bird, v, phase)
	var before := bird._body.transform
	_check(not SIP.apply(bird, v, NAN).is_finite() and bird._body.transform.is_equal_approx(before),
		"Invalid time does not alter the rig")
	bird.free()
	print("WREN SIP ", checks, " checks, ", failures, " failures")
	quit(1 if failures else 0)
